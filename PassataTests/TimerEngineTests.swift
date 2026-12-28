import Foundation
import XCTest
@testable import Passata

@MainActor
final class TimerEngineTests: XCTestCase {
    func testCompletionCallbackAndTransitionAreEmittedExactlyOnce() {
        let clock = TestDateProvider(now: Date(timeIntervalSinceReferenceDate: 1_000))
        var completions = 0
        var completedEvents = 0
        let engine = TimerEngine(
            durationProvider: TestDurationProvider(autoStartNext: false),
            dateProvider: clock,
            persister: TestTimerStateStore(),
            onPhaseCompleted: { completions += 1 },
            onStateChange: { _, kind in
                if case .completed = kind { completedEvents += 1 }
            }
        )

        engine.start()
        clock.now = clock.now.addingTimeInterval(120)
        for _ in 0..<3 {
            engine.recomputeRemaining()
            engine.checkForCompletion()
        }

        XCTAssertEqual(engine.status, .complete)
        XCTAssertEqual(engine.remainingSeconds, 0)
        XCTAssertEqual(completions, 1)
        XCTAssertEqual(completedEvents, 1)
    }

    func testTogglePrimaryDispatchesToEachStatusAppropriateAction() {
        let now = Date(timeIntervalSinceReferenceDate: 1_000)

        let idle = makeEngine(clock: TestDateProvider(now: now))
        idle.togglePrimary()
        XCTAssertEqual(idle.status, .running)

        let running = makeEngine(clock: TestDateProvider(now: now))
        running.start()
        running.togglePrimary()
        XCTAssertEqual(running.status, .paused)

        let paused = makeEngine(clock: TestDateProvider(now: now))
        paused.start()
        paused.pause()
        paused.togglePrimary()
        XCTAssertEqual(paused.status, .running)

        let complete = makeEngine(
            clock: TestDateProvider(now: now),
            store: TestTimerStateStore(snapshot: TimerSnapshot(
                phase: .focus,
                status: .complete,
                sessionIndex: 1,
                endDate: nil,
                pausedRemaining: nil
            ))
        )
        complete.togglePrimary()
        XCTAssertEqual(complete.status, .complete)
    }

    func testControlFeedbackTokenTracksManualActionsButNotTimerCompletion() async {
        let clock = TestDateProvider(now: Date(timeIntervalSinceReferenceDate: 1_000))
        let delay = ManualAutoAdvanceDelay()
        let engine = makeEngine(clock: clock, autoAdvanceDelay: delay)

        XCTAssertEqual(engine.controlFeedbackToken, 0)
        engine.start()
        XCTAssertEqual(engine.controlFeedbackToken, 1)
        engine.pause()
        XCTAssertEqual(engine.controlFeedbackToken, 2)
        engine.resume()
        XCTAssertEqual(engine.controlFeedbackToken, 3)
        engine.restartCurrentPhase()
        XCTAssertEqual(engine.controlFeedbackToken, 3)
        engine.onSkip()
        XCTAssertEqual(engine.controlFeedbackToken, 4)
        engine.onReset()
        XCTAssertEqual(engine.controlFeedbackToken, 5)

        engine.start()
        XCTAssertEqual(engine.controlFeedbackToken, 6)
        clock.now = clock.now.addingTimeInterval(TimeInterval(engine.currentPhaseDuration + 1))
        engine.checkForCompletion()
        XCTAssertEqual(engine.controlFeedbackToken, 6)
        await delay.waitForCallCount(1)
        delay.resumeNext()
        let completedPhase = engine.phase
        for _ in 0..<10_000 where engine.phase == completedPhase {
            await Task.yield()
        }
        XCTAssertEqual(engine.controlFeedbackToken, 6)
    }

    func testManualTransitionsCancelPendingAutoAdvanceEvenIfAnotherPhaseCompletes() async {
        let actions: [(String, (TimerEngine) -> Void, Phase)] = [
            ("reset", { $0.onReset() }, .focus),
            ("restart cycle", { $0.restartCycle() }, .focus),
            ("skip", { $0.onSkip() }, .shortBreak),
            ("start next", { $0.onStartNext() }, .shortBreak)
        ]
        for (name, action, expectedPhase) in actions {
            let clock = TestDateProvider(now: Date(timeIntervalSinceReferenceDate: 1_000))
            let delay = ManualAutoAdvanceDelay()
            let durationProvider = TestDurationProvider()
            let engine = makeEngine(clock: clock, autoAdvanceDelay: delay, durationProvider: durationProvider)
            engine.start()
            clock.now = clock.now.addingTimeInterval(121)
            engine.checkForCompletion()
            await delay.waitForCallCount(1)

            action(engine)
            XCTAssertEqual(engine.phase, expectedPhase, name)
            XCTAssertEqual(engine.sessionIndex, 1, name)
            await delay.waitForCancellationCount(1)
            XCTAssertFalse(engine.isAutoAdvancePending, name)

            var staleAdvanceOccurred = false
            engine.onStateChange = { _, kind in
                if case .startedNext = kind { staleAdvanceOccurred = true }
            }
            durationProvider.autoStartNext = false
            if engine.status != .running { engine.start() }
            let phaseDuration: TimeInterval = expectedPhase == .shortBreak ? 60 : 120
            clock.now = clock.now.addingTimeInterval(phaseDuration + 1)
            engine.checkForCompletion()
            XCTAssertEqual(engine.status, .complete, name)
            await Task.yield()
            XCTAssertFalse(staleAdvanceOccurred, name)
        }
    }

    func testEngineTraversesAFullFourSessionCycle() {
        let clock = TestDateProvider(now: Date(timeIntervalSinceReferenceDate: 1_000))
        let engine = makeEngine(clock: clock)
        let expected: [(Phase, Int, Int)] = [
            (.shortBreak, 1, 60), (.focus, 2, 120),
            (.shortBreak, 2, 60), (.focus, 3, 120),
            (.shortBreak, 3, 60), (.focus, 4, 120),
            (.longBreak, 4, 180), (.focus, 1, 120)
        ]

        for (index, step) in expected.enumerated() {
            if index.isMultiple(of: 2) { engine.onSkip() } else { engine.onStartNext() }
            XCTAssertEqual(engine.phase, step.0, "Transition \(index)")
            XCTAssertEqual(engine.sessionIndex, step.1, "Transition \(index)")
            XCTAssertEqual(engine.remainingSeconds, step.2, "Transition \(index)")
            XCTAssertEqual(engine.status, index == 0 ? .idle : .running)
        }
    }

    func testSkipStartsNextPhaseOnlyWhenAutoStartIsEnabledForAnActivePhase() {
        let now = Date(timeIntervalSinceReferenceDate: 1_000)

        let running = makeEngine(clock: TestDateProvider(now: now))
        running.start()
        running.onSkip()
        XCTAssertEqual(running.phase, .shortBreak)
        XCTAssertEqual(running.status, .running)

        let paused = makeEngine(clock: TestDateProvider(now: now))
        paused.start()
        paused.pause()
        paused.onSkip()
        XCTAssertEqual(paused.phase, .shortBreak)
        XCTAssertEqual(paused.status, .running)

        let disabled = makeEngine(clock: TestDateProvider(now: now), autoStartNext: false)
        disabled.start()
        disabled.onSkip()
        XCTAssertEqual(disabled.phase, .shortBreak)
        XCTAssertEqual(disabled.status, .idle)

        let pausedDisabled = makeEngine(clock: TestDateProvider(now: now), autoStartNext: false)
        pausedDisabled.start()
        pausedDisabled.pause()
        pausedDisabled.onSkip()
        XCTAssertEqual(pausedDisabled.phase, .shortBreak)
        XCTAssertEqual(pausedDisabled.status, .idle)

        let waiting = makeEngine(clock: TestDateProvider(now: now))
        waiting.onSkip()
        XCTAssertEqual(waiting.phase, .shortBreak)
        XCTAssertEqual(waiting.status, .idle)

        let completed = makeEngine(
            clock: TestDateProvider(now: now),
            store: TestTimerStateStore(snapshot: TimerSnapshot(
                phase: .focus,
                status: .complete,
                sessionIndex: 1,
                endDate: nil,
                pausedRemaining: nil
            ))
        )
        completed.onSkip()
        XCTAssertEqual(completed.phase, .shortBreak)
        XCTAssertEqual(completed.status, .idle)

        let longBreak = makeEngine(
            clock: TestDateProvider(now: now),
            store: TestTimerStateStore(snapshot: TimerSnapshot(
                phase: .longBreak,
                status: .idle,
                sessionIndex: 4,
                endDate: nil,
                pausedRemaining: nil
            ))
        )
        longBreak.onSkip()
        XCTAssertEqual(longBreak.phase, .focus)
        XCTAssertEqual(longBreak.sessionIndex, 1)
        XCTAssertEqual(longBreak.status, .idle)

        let cycleComplete = makeEngine(
            clock: TestDateProvider(now: now),
            store: TestTimerStateStore(snapshot: TimerSnapshot(
                phase: .longBreak,
                status: .complete,
                sessionIndex: 4,
                endDate: nil,
                pausedRemaining: nil
            ))
        )
        cycleComplete.onSkip()
        XCTAssertEqual(cycleComplete.phase, .focus)
        XCTAssertEqual(cycleComplete.sessionIndex, 1)
        XCTAssertEqual(cycleComplete.status, .idle)
    }

    func testCardPauseAndResumeApplyOnceWithoutRecordingControlFeedback() {
        let now = Date(timeIntervalSinceReferenceDate: 1_000)
        let clock = TestDateProvider(now: now)
        var events: [TimerEngine.TransitionKind] = []
        let engine = TimerEngine(
            durationProvider: TestDurationProvider(),
            dateProvider: clock,
            persister: TestTimerStateStore(),
            onStateChange: { _, kind in events.append(kind) }
        )

        engine.start()
        let feedbackToken = engine.controlFeedbackToken
        events.removeAll()
        engine.performCardCommand(.pause, expectedPhase: .focus, expectedSession: 1)

        guard case .paused = engine.state else {
            XCTFail("The matching pause command should pause the running phase")
            return
        }
        XCTAssertEqual(events.count, 1)
        if case .reanchored = events[0] {} else { XCTFail("Pause should emit one reanchored state") }
        XCTAssertEqual(engine.controlFeedbackToken, feedbackToken)

        events.removeAll()
        engine.performCardCommand(.resume, expectedPhase: .focus, expectedSession: 1)

        guard case .running = engine.state else {
            XCTFail("The matching resume command should resume the paused phase")
            return
        }
        XCTAssertEqual(events.count, 1)
        if case .reanchored = events[0] {} else { XCTFail("Resume should emit one reanchored state") }
        XCTAssertEqual(engine.controlFeedbackToken, feedbackToken)
    }

    func testCardSkipStartsNextPhaseOrWaitsAccordingToCycleRules() {
        let now = Date(timeIntervalSinceReferenceDate: 1_000)
        let running = makeEngine(clock: TestDateProvider(now: now))
        running.start()
        let feedbackToken = running.controlFeedbackToken
        var runningEvents: [TimerEngine.TransitionKind] = []
        running.onStateChange = { _, kind in runningEvents.append(kind) }

        running.performCardCommand(.skip, expectedPhase: .focus, expectedSession: 1)

        XCTAssertEqual(running.phase, .shortBreak)
        XCTAssertEqual(running.status, .running)
        XCTAssertEqual(runningEvents.count, 1)
        if case .reanchored = runningEvents[0] {} else { XCTFail("Started next phase should emit one reanchored state") }
        XCTAssertEqual(running.controlFeedbackToken, feedbackToken)

        let waiting = makeEngine(clock: TestDateProvider(now: now), autoStartNext: false)
        waiting.start()
        var waitingEvents: [TimerEngine.TransitionKind] = []
        waiting.onStateChange = { _, kind in waitingEvents.append(kind) }

        waiting.performCardCommand(.skip, expectedPhase: .focus, expectedSession: 1)

        XCTAssertEqual(waiting.phase, .shortBreak)
        XCTAssertEqual(waiting.status, .idle)
        XCTAssertEqual(waitingEvents.count, 1)
        if case .reconciled = waitingEvents[0] {} else { XCTFail("Waiting phase should emit one reconciled state") }
    }

    func testIdleCardSkipOnlyReconcilesTheCurrentOccurrence() {
        let engine = makeEngine(clock: TestDateProvider(now: Date(timeIntervalSinceReferenceDate: 1_000)))
        var events: [TimerEngine.TransitionKind] = []
        engine.onStateChange = { _, kind in events.append(kind) }
        let controlFeedbackToken = engine.controlFeedbackToken

        engine.performCardCommand(.skip, expectedPhase: .focus, expectedSession: 1)

        XCTAssertEqual(engine.phase, .focus)
        XCTAssertEqual(engine.sessionIndex, 1)
        XCTAssertEqual(engine.status, .idle)
        XCTAssertEqual(events.count, 1)
        if case .reconciled = events[0] {} else { XCTFail("An idle skip should reconcile the existing card") }
        XCTAssertEqual(engine.controlFeedbackToken, controlFeedbackToken)
    }

    func testCycleRuleChangeCancelsPendingAutomaticAdvance() async {
        let clock = TestDateProvider(now: Date(timeIntervalSinceReferenceDate: 1_000))
        let delay = ManualAutoAdvanceDelay()
        let durationProvider = TestDurationProvider()
        let engine = makeEngine(clock: clock, autoAdvanceDelay: delay, durationProvider: durationProvider)
        engine.start()
        clock.now = clock.now.addingTimeInterval(TimeInterval(engine.currentPhaseDuration))
        engine.checkForCompletion()
        await delay.waitForCallCount(1)
        XCTAssertTrue(engine.isAutoAdvancePending)

        durationProvider.cycleRules = CycleRules(sessionsPerCycle: 4, autoStartBreaks: false)
        engine.cancelPendingAutomaticAdvanceIfDisabled()

        await delay.waitForCancellationCount(1)
        XCTAssertFalse(engine.isAutoAdvancePending)
        delay.resumeNext()
        for _ in 0..<10_000 where engine.status != .complete { await Task.yield() }
        XCTAssertEqual(engine.phase, .focus)
        XCTAssertEqual(engine.status, .complete)
    }

    func testStaleCardCommandOnlyReconcilesAndCannotSkipTwice() {
        let now = Date(timeIntervalSinceReferenceDate: 1_000)
        let engine = makeEngine(clock: TestDateProvider(now: now))
        engine.start()
        var events: [TimerEngine.TransitionKind] = []
        engine.onStateChange = { _, kind in events.append(kind) }
        let feedbackToken = engine.controlFeedbackToken

        engine.performCardCommand(.skip, expectedPhase: .focus, expectedSession: 1)
        engine.performCardCommand(.skip, expectedPhase: .focus, expectedSession: 1)

        XCTAssertEqual(engine.phase, .shortBreak)
        XCTAssertEqual(engine.sessionIndex, 1)
        XCTAssertEqual(engine.status, .running)
        XCTAssertEqual(events.count, 2)
        XCTAssertTrue(events.allSatisfy { if case .reanchored = $0 { true } else { false } })
        XCTAssertEqual(engine.controlFeedbackToken, feedbackToken)
    }

    func testCardCommandCatchesUpAndReanchorsAfterSuspendedFinishAnimation() {
        let clock = TestDateProvider(now: Date(timeIntervalSinceReferenceDate: 1_000))
        let engine = makeEngine(clock: clock)
        engine.start()
        let originalEndDate: Date
        if case .running(_, let endDate) = engine.state {
            originalEndDate = endDate
        } else {
            XCTFail("Timer should be running")
            return
        }
        clock.now = originalEndDate.addingTimeInterval(0.5)
        var events: [TimerEngine.TransitionKind] = []
        engine.onStateChange = { _, kind in events.append(kind) }
        let feedbackToken = engine.controlFeedbackToken

        engine.performCardCommand(.pause, expectedPhase: .focus, expectedSession: 1)

        XCTAssertEqual(engine.phase, .shortBreak)
        XCTAssertEqual(engine.sessionIndex, 1)
        XCTAssertEqual(engine.status, .running)
        XCTAssertEqual(engine.remainingSeconds, 60)
        if case .running(_, let endDate) = engine.state {
            XCTAssertEqual(endDate, originalEndDate.addingTimeInterval(60))
        } else {
            XCTFail("Catch-up should start a fresh next phase")
        }
        XCTAssertEqual(events.count, 1)
        if case .reanchored = events[0] {} else { XCTFail("Catch-up should emit one reanchored state") }
        XCTAssertEqual(engine.controlFeedbackToken, feedbackToken)
    }

    func testCardCommandDuringFinishAnimationUsesVisibleNextPhaseAndCancelsAutoAdvance() async {
        let clock = TestDateProvider(now: Date(timeIntervalSinceReferenceDate: 1_000))
        let delay = ManualAutoAdvanceDelay()
        let engine = makeEngine(clock: clock, autoAdvanceDelay: delay)
        engine.start()
        guard case .running(_, let phaseEnd) = engine.state else {
            return XCTFail("Timer should be running")
        }

        clock.now = phaseEnd.addingTimeInterval(0.5)
        engine.checkForCompletion()
        await delay.waitForCallCount(1)
        XCTAssertEqual(engine.status, .complete)
        XCTAssertTrue(engine.isAutoAdvancePending)

        var events: [TimerEngine.TransitionKind] = []
        engine.onStateChange = { _, kind in events.append(kind) }
        let feedbackToken = engine.controlFeedbackToken
        engine.performCardCommand(.pause, expectedPhase: .shortBreak, expectedSession: 1)
        await delay.waitForCancellationCount(1)

        XCTAssertEqual(engine.phase, .shortBreak)
        XCTAssertEqual(engine.sessionIndex, 1)
        XCTAssertEqual(engine.status, .paused)
        XCTAssertEqual(engine.remainingSeconds, 60)
        XCTAssertFalse(engine.isAutoAdvancePending)
        XCTAssertEqual(events.count, 1)
        if case .reanchored = events[0] {} else { XCTFail("The card should receive one paused phase reanchor") }
        XCTAssertEqual(engine.controlFeedbackToken, feedbackToken)
    }

    func testCardCommandRejectsACommandForAnotherPhaseOccurrence() {
        let now = Date(timeIntervalSinceReferenceDate: 1_000)
        let engine = makeEngine(clock: TestDateProvider(now: now))
        engine.start()
        var events: [TimerEngine.TransitionKind] = []
        engine.onStateChange = { _, kind in events.append(kind) }

        engine.performCardCommand(.pause, expectedPhase: .focus, expectedSession: 2)

        XCTAssertEqual(engine.phase, .focus)
        XCTAssertEqual(engine.sessionIndex, 1)
        XCTAssertEqual(engine.status, .running)
        XCTAssertEqual(events.count, 1)
        if case .reanchored = events[0] {} else { XCTFail("Stale card should receive one state correction") }
    }

    func testSkipUpcomingBreakMovesToTheNextFocusAndHonoursAutoStart() {
        let now = Date(timeIntervalSinceReferenceDate: 1_000)

        let middle = makeEngine(
            clock: TestDateProvider(now: now),
            store: TestTimerStateStore(snapshot: TimerSnapshot(
                phase: .focus,
                status: .complete,
                sessionIndex: 2,
                endDate: nil,
                pausedRemaining: nil
            ))
        )
        middle.skipUpcomingBreak()
        XCTAssertEqual(middle.phase, .focus)
        XCTAssertEqual(middle.sessionIndex, 3)
        XCTAssertEqual(middle.status, .running)

        let last = makeEngine(
            clock: TestDateProvider(now: now),
            store: TestTimerStateStore(snapshot: TimerSnapshot(
                phase: .focus,
                status: .complete,
                sessionIndex: 4,
                endDate: nil,
                pausedRemaining: nil
            ))
        )
        last.skipUpcomingBreak()
        XCTAssertEqual(last.phase, .focus)
        XCTAssertEqual(last.sessionIndex, 1)
        XCTAssertEqual(last.status, .running)

        let waiting = makeEngine(
            clock: TestDateProvider(now: now),
            store: TestTimerStateStore(snapshot: TimerSnapshot(
                phase: .focus,
                status: .complete,
                sessionIndex: 2,
                endDate: nil,
                pausedRemaining: nil
            )),
            autoStartNext: false
        )
        waiting.skipUpcomingBreak()
        XCTAssertEqual(waiting.phase, .focus)
        XCTAssertEqual(waiting.sessionIndex, 3)
        XCTAssertEqual(waiting.status, .idle)

        let notFocus = makeEngine(
            clock: TestDateProvider(now: now),
            store: TestTimerStateStore(snapshot: TimerSnapshot(
                phase: .shortBreak,
                status: .complete,
                sessionIndex: 2,
                endDate: nil,
                pausedRemaining: nil
            ))
        )
        notFocus.skipUpcomingBreak()
        XCTAssertEqual(notFocus.phase, .shortBreak)
        XCTAssertEqual(notFocus.status, .complete)
    }

    func testFractionalRemainingRoundsUpConsistentlyEverywhere() {
        let clock = TestDateProvider(now: Date(timeIntervalSinceReferenceDate: 1_000))
        let durationProvider = TestDurationProvider()
        let engine = makeEngine(clock: clock, durationProvider: durationProvider)
        engine.start()
        clock.now = clock.now.addingTimeInterval(30.25)
        engine.recomputeRemaining()
        XCTAssertEqual(engine.remainingSeconds, 90)

        engine.pause()
        XCTAssertEqual(engine.state, .paused(phaseDuration: 120, remaining: 89.75))
        XCTAssertEqual(engine.remainingSeconds, 90)
        XCTAssertEqual(engine.currentRenderState, .paused(remainingSeconds: 90, phaseDurationSeconds: 120))
        clock.now = clock.now.addingTimeInterval(500)
        engine.recomputeRemaining()
        XCTAssertEqual(engine.remainingSeconds, 90)
    }

    func testPhaseSequencingCoversEveryTransition() {
        let rules = CycleRules(sessionsPerCycle: 4)
        let beforeCycleEnd = Phase.focus.next(sessionIndex: 3, rules: rules)
        XCTAssertEqual(beforeCycleEnd.phase, .shortBreak)
        XCTAssertEqual(beforeCycleEnd.sessionIndex, 3)

        let cycleEnd = Phase.focus.next(sessionIndex: 4, rules: rules)
        XCTAssertEqual(cycleEnd.phase, .longBreak)
        XCTAssertEqual(cycleEnd.sessionIndex, 4)

        let afterShortBreak = Phase.shortBreak.next(sessionIndex: 2, rules: rules)
        XCTAssertEqual(afterShortBreak.phase, .focus)
        XCTAssertEqual(afterShortBreak.sessionIndex, 3)

        let afterLongBreak = Phase.longBreak.next(sessionIndex: 4, rules: rules)
        XCTAssertEqual(afterLongBreak.phase, .focus)
        XCTAssertEqual(afterLongBreak.sessionIndex, 1)
    }

    func testCycleRulesKeepTheClassicAutomaticTransitionPath() {
        let rules = CycleRules(sessionsPerCycle: TimerSettings.classicSessionsPerCycle)

        XCTAssertTrue(rules.continuesAutomatically(after: .focus, sessionIndex: 1))
        XCTAssertTrue(rules.continuesAutomatically(after: .shortBreak, sessionIndex: 1))
        XCTAssertTrue(rules.continuesAutomatically(after: .focus, sessionIndex: 4))
        XCTAssertFalse(rules.continuesAutomatically(after: .longBreak, sessionIndex: 4))
    }

    func testShortBreakAfterCycleBoundaryStartsTheNextCycleAtFocusOne() {
        for longBreakEnabled in [false, true] {
            let next = Phase.shortBreak.next(
                sessionIndex: 4,
                rules: CycleRules(sessionsPerCycle: 4, longBreakEnabled: longBreakEnabled)
            )

            XCTAssertEqual(next.phase, .focus)
            XCTAssertEqual(next.sessionIndex, 1)
        }
    }

    func testEveryCycleRuleCombinationBuildsTheExpectedNotificationChain() {
        let now = Date(timeIntervalSinceReferenceDate: 20_000)
        let completeCycleWithLongBreak: [Phase] = [
            .focus, .shortBreak, .focus, .shortBreak,
            .focus, .shortBreak, .focus, .longBreak
        ]
        let completeCycleWithoutLongBreak: [Phase] = [
            .focus, .shortBreak, .focus, .shortBreak,
            .focus, .shortBreak, .focus, .shortBreak
        ]

        for longBreakEnabled in [false, true] {
            for autoStartBreaks in [false, true] {
                for autoStartFocus in [false, true] {
                    let rules = CycleRules(
                        sessionsPerCycle: 4,
                        longBreakEnabled: longBreakEnabled,
                        autoStartBreaks: autoStartBreaks,
                        autoStartFocus: autoStartFocus
                    )
                    let engine = makeEngine(
                        clock: TestDateProvider(now: now),
                        durationProvider: TestDurationProvider(cycleRules: rules)
                    )
                    engine.start()

                    let expectedCycle = longBreakEnabled
                        ? completeCycleWithLongBreak
                        : completeCycleWithoutLongBreak
                    let expectedCount = autoStartBreaks
                        ? (autoStartFocus ? expectedCycle.count : 2)
                        : 1
                    XCTAssertEqual(
                        engine.upcomingBoundaries.map(\.phase),
                        Array(expectedCycle.prefix(expectedCount)),
                        "longBreak=\(longBreakEnabled), breaks=\(autoStartBreaks), focus=\(autoStartFocus)"
                    )
                }
            }
        }
    }

    func testEveryCycleRuleCombinationCatchesUpToItsNextWaitingPhase() {
        let boundary = Date(timeIntervalSinceReferenceDate: 20_000)

        for longBreakEnabled in [false, true] {
            for autoStartBreaks in [false, true] {
                for autoStartFocus in [false, true] {
                    let rules = CycleRules(
                        sessionsPerCycle: 4,
                        longBreakEnabled: longBreakEnabled,
                        autoStartBreaks: autoStartBreaks,
                        autoStartFocus: autoStartFocus
                    )
                    let engine = TimerEngine(
                        durationProvider: TestDurationProvider(cycleRules: rules),
                        dateProvider: TestDateProvider(now: boundary.addingTimeInterval(10_000)),
                        persister: TestTimerStateStore(snapshot: TimerSnapshot(
                            phase: .focus,
                            status: .running,
                            sessionIndex: 1,
                            endDate: boundary,
                            pausedRemaining: nil
                        ))
                    )
                    let expectedPhase: Phase = !autoStartBreaks
                        ? .focus
                        : (!autoStartFocus ? .shortBreak : (longBreakEnabled ? .longBreak : .shortBreak))
                    let expectedSessionIndex = !autoStartBreaks
                        ? 1
                        : (!autoStartFocus ? 1 : 4)

                    XCTAssertEqual(engine.phase, expectedPhase)
                    XCTAssertEqual(engine.sessionIndex, expectedSessionIndex)
                    XCTAssertEqual(engine.status, .complete)
                }
            }
        }
    }

    func testCatchUpContinuesPastThePublishedPhaseScheduleLimit() {
        let boundary = Date(timeIntervalSinceReferenceDate: 20_000)
        let engine = TimerEngine(
            durationProvider: TestDurationProvider(cycleRules: CycleRules(sessionsPerCycle: 12)),
            dateProvider: TestDateProvider(now: boundary.addingTimeInterval(1_380)),
            persister: TestTimerStateStore(snapshot: TimerSnapshot(
                phase: .focus,
                status: .running,
                sessionIndex: 1,
                endDate: boundary,
                pausedRemaining: nil
            ))
        )

        XCTAssertEqual(engine.phase, .focus)
        XCTAssertEqual(engine.sessionIndex, 9)
        XCTAssertEqual(engine.status, .running)
        XCTAssertEqual(engine.remainingSeconds, 60)
        XCTAssertEqual(engine.upcomingBoundaries.first?.phase, .focus)
        XCTAssertEqual(engine.upcomingBoundaries.first?.sessionIndex, 9)
        XCTAssertEqual(engine.upcomingBoundaries.count, 8, "The notification schedule remains bounded independently of catch-up.")
    }

    func testEveryCycleRuleCombinationDrivesTheLiveAutoAdvancePath() async {
        let cycleWithLongBreak: [Phase] = [
            .focus, .shortBreak, .focus, .shortBreak,
            .focus, .shortBreak, .focus, .longBreak
        ]
        let cycleWithoutLongBreak: [Phase] = [
            .focus, .shortBreak, .focus, .shortBreak,
            .focus, .shortBreak, .focus, .shortBreak
        ]

        for longBreakEnabled in [false, true] {
            for autoStartBreaks in [false, true] {
                for autoStartFocus in [false, true] {
                    let clock = TestDateProvider(now: Date(timeIntervalSinceReferenceDate: 30_000))
                    let delay = ManualAutoAdvanceDelay()
                    let rules = CycleRules(
                        sessionsPerCycle: 4,
                        longBreakEnabled: longBreakEnabled,
                        autoStartBreaks: autoStartBreaks,
                        autoStartFocus: autoStartFocus
                    )
                    let engine = makeEngine(
                        clock: clock,
                        autoAdvanceDelay: delay,
                        durationProvider: TestDurationProvider(cycleRules: rules)
                    )
                    let expectedSequence = longBreakEnabled ? cycleWithLongBreak : cycleWithoutLongBreak
                    var observedPhases: [Phase] = []
                    engine.start()

                    for (index, expectedPhase) in expectedSequence.enumerated() {
                        let expectedSessionIndex = index / 2 + 1
                        XCTAssertEqual(engine.phase, expectedPhase)
                        XCTAssertEqual(engine.sessionIndex, expectedSessionIndex)
                        observedPhases.append(engine.phase)
                        guard case .running(_, let phaseEnd) = engine.currentRenderState else {
                            XCTFail("Expected a running phase at index \(index)")
                            break
                        }
                        let continues = rules.continuesAutomatically(
                            after: engine.phase,
                            sessionIndex: engine.sessionIndex
                        )
                        clock.now = phaseEnd
                        engine.checkForCompletion()
                        guard continues else { break }

                        await delay.waitForCallCount(index + 1)
                        let completedPhase = engine.phase
                        delay.resumeNext()
                        for _ in 0..<10_000 where engine.phase == completedPhase {
                            await Task.yield()
                        }
                    }

                    let expectedCount = autoStartBreaks
                        ? (autoStartFocus ? expectedSequence.count : 2)
                        : 1
                    XCTAssertEqual(observedPhases.count, expectedCount)
                    XCTAssertEqual(engine.status, .complete)
                }
            }
        }
    }

    func testEngineUsesDifferentAutoStartSettingsForBreaksAndFocus() async {
        let now = Date(timeIntervalSinceReferenceDate: 1_000)
        let clock = TestDateProvider(now: now)
        let delay = ManualAutoAdvanceDelay()
        let rules = CycleRules(
            sessionsPerCycle: TimerSettings.classicSessionsPerCycle,
            autoStartBreaks: false,
            autoStartFocus: true
        )
        let engine = makeEngine(
            clock: clock,
            autoAdvanceDelay: delay,
            durationProvider: TestDurationProvider(cycleRules: rules)
        )

        engine.start()
        engine.onSkip()
        XCTAssertEqual(engine.phase, .shortBreak)
        XCTAssertEqual(engine.status, .idle, "A disabled break auto-start leaves the short break waiting")

        engine.start()
        clock.now = clock.now.addingTimeInterval(61)
        engine.checkForCompletion()
        await delay.waitForCallCount(1)
        delay.resumeNext()
        let completedPhase = engine.phase
        for _ in 0..<10_000 where engine.phase == completedPhase {
            await Task.yield()
        }

        XCTAssertEqual(engine.phase, .focus)
        XCTAssertEqual(engine.status, .running, "An enabled focus auto-start begins Focus 2 after the break")
    }

    func testDisablingNextPhaseAutoStartDuringFinishReschedulesExternalState() async {
        let clock = TestDateProvider(now: Date(timeIntervalSinceReferenceDate: 1_000))
        let delay = ManualAutoAdvanceDelay()
        let durationProvider = TestDurationProvider()
        let engine = makeEngine(
            clock: clock,
            autoAdvanceDelay: delay,
            durationProvider: durationProvider
        )
        var events: [TimerEngine.TransitionKind] = []
        engine.onStateChange = { _, kind in events.append(kind) }

        engine.start()
        clock.now = clock.now.addingTimeInterval(120)
        engine.checkForCompletion()
        await delay.waitForCallCount(1)

        durationProvider.cycleRules = CycleRules(
            sessionsPerCycle: 4,
            autoStartBreaks: false,
            autoStartFocus: true
        )
        delay.resumeNext()
        for _ in 0..<10_000 where events.count < 3 {
            await Task.yield()
        }

        XCTAssertEqual(engine.phase, .focus)
        XCTAssertEqual(engine.status, .complete)
        XCTAssertEqual(events, [.started, .completed, .completed])
    }

    func testLongBreakDisabledStopsAfterTheFinalShortBreakAndCanStartAnotherCycle() async {
        let clock = TestDateProvider(now: Date(timeIntervalSinceReferenceDate: 1_000))
        let delay = ManualAutoAdvanceDelay()
        let rules = CycleRules(sessionsPerCycle: 4, longBreakEnabled: false)
        let engine = makeEngine(
            clock: clock,
            autoAdvanceDelay: delay,
            durationProvider: TestDurationProvider(cycleRules: rules)
        )
        let expectedPhases: [Phase] = [
            .focus, .shortBreak, .focus, .shortBreak,
            .focus, .shortBreak, .focus, .shortBreak
        ]

        engine.start()
        for (index, expectedPhase) in expectedPhases.enumerated() {
            XCTAssertEqual(engine.phase, expectedPhase, "Phase \(index + 1)")
            XCTAssertEqual(engine.sessionIndex, index / 2 + 1, "Phase \(index + 1)")
            guard case .running(_, let phaseEnd) = engine.currentRenderState else {
                return XCTFail("Phase \(index + 1) should be running before it completes")
            }

            clock.now = phaseEnd
            engine.checkForCompletion()

            if index < expectedPhases.count - 1 {
                await delay.waitForCallCount(index + 1)
                delay.resumeNext()
                let completedPhase = engine.phase
                for _ in 0..<10_000 where engine.phase == completedPhase {
                    await Task.yield()
                }
            }
        }

        XCTAssertEqual(engine.phase, .shortBreak)
        XCTAssertEqual(engine.sessionIndex, 4)
        XCTAssertEqual(engine.status, .complete)
        XCTAssertFalse(engine.isAutoAdvancePending)
        XCTAssertFalse(rules.continuesAutomatically(after: engine.phase, sessionIndex: engine.sessionIndex))

        engine.onStartNext()

        XCTAssertEqual(engine.phase, .focus)
        XCTAssertEqual(engine.sessionIndex, 1)
        XCTAssertEqual(engine.status, .running)
    }

    func testCatchUpStopsAtFinalShortBreakWhenLongBreakIsDisabled() {
        let boundary = Date(timeIntervalSinceReferenceDate: 1_000)
        let now = boundary.addingTimeInterval(61)
        let rules = CycleRules(sessionsPerCycle: 4, longBreakEnabled: false)
        let engine = TimerEngine(
            durationProvider: TestDurationProvider(cycleRules: rules),
            dateProvider: TestDateProvider(now: now),
            persister: TestTimerStateStore(snapshot: TimerSnapshot(
                phase: .focus,
                status: .running,
                sessionIndex: 4,
                endDate: boundary,
                pausedRemaining: nil
            ))
        )

        XCTAssertEqual(engine.phase, .shortBreak)
        XCTAssertEqual(engine.sessionIndex, 4)
        XCTAssertEqual(engine.status, .complete)
    }

    func testNotificationBoundariesStopAfterFinalShortBreakWhenLongBreakIsDisabled() {
        let now = Date(timeIntervalSinceReferenceDate: 1_000)
        let rules = CycleRules(sessionsPerCycle: 4, longBreakEnabled: false)
        let engine = TimerEngine(
            durationProvider: TestDurationProvider(cycleRules: rules),
            dateProvider: TestDateProvider(now: now),
            persister: TestTimerStateStore(snapshot: TimerSnapshot(
                phase: .focus,
                status: .running,
                sessionIndex: 1,
                endDate: now.addingTimeInterval(120),
                pausedRemaining: nil
            ))
        )

        XCTAssertEqual(engine.upcomingBoundaries.map(\.phase), [
            .focus, .shortBreak, .focus, .shortBreak,
            .focus, .shortBreak, .focus, .shortBreak
        ])
        XCTAssertEqual(engine.upcomingBoundaries.last?.sessionIndex, 4)
    }

    func testStartPauseAndResumeUseTheInjectedClock() {
        let clock = TestDateProvider(now: Date(timeIntervalSinceReferenceDate: 1_000))
        let store = TestTimerStateStore()
        let engine = makeEngine(clock: clock, store: store)

        engine.start()
        XCTAssertEqual(engine.status, .running)
        XCTAssertEqual(store.latest?.endDate, clock.now.addingTimeInterval(120))

        clock.now = clock.now.addingTimeInterval(30)
        engine.pause()
        XCTAssertEqual(engine.status, .paused)
        XCTAssertEqual(engine.remainingSeconds, 90)

        clock.now = clock.now.addingTimeInterval(500)
        engine.resume()
        XCTAssertEqual(engine.status, .running)
        XCTAssertEqual(store.latest?.endDate, clock.now.addingTimeInterval(90))
    }

    func testResetIsIdleNoOpAndOtherwiseKeepsPhaseAndSession() {
        let clock = TestDateProvider(now: Date(timeIntervalSinceReferenceDate: 1_000))
        let store = TestTimerStateStore()
        let engine = makeEngine(clock: clock, store: store)

        engine.onReset()
        XCTAssertNil(store.latest)
        XCTAssertEqual(engine.status, .idle)
        XCTAssertEqual(engine.phase, .focus)
        XCTAssertEqual(engine.sessionIndex, 1)

        engine.onSkip()
        XCTAssertEqual(engine.phase, .shortBreak)
        XCTAssertEqual(engine.sessionIndex, 1)
        engine.start()
        engine.onReset()
        XCTAssertEqual(engine.status, .idle)
        XCTAssertEqual(engine.remainingSeconds, 60)
        XCTAssertEqual(engine.phase, .shortBreak)
        XCTAssertEqual(engine.sessionIndex, 1)
    }

    func testPhaseResetRestoresFullDurationFromRunningAndPausedProgress() {
        for shouldPause in [false, true] {
            let clock = TestDateProvider(now: Date(timeIntervalSinceReferenceDate: 1_000))
            let store = TestTimerStateStore()
            var resetWasEmitted = false
            let engine = TimerEngine(
                durationProvider: TestDurationProvider(autoStartNext: false),
                dateProvider: clock,
                persister: store,
                onStateChange: { _, kind in
                    if case .reset = kind { resetWasEmitted = true }
                }
            )

            engine.onSkip()
            engine.start()
            clock.now = clock.now.addingTimeInterval(20)
            engine.recomputeRemaining()
            XCTAssertEqual(engine.remainingSeconds, 40)
            if shouldPause { engine.pause() }

            engine.onReset()

            XCTAssertEqual(engine.phase, .shortBreak)
            XCTAssertEqual(engine.sessionIndex, 1)
            XCTAssertEqual(engine.status, .idle)
            XCTAssertEqual(engine.remainingSeconds, 60)
            XCTAssertEqual(store.latest?.phase, .shortBreak)
            XCTAssertEqual(store.latest?.status, .idle)
            XCTAssertNil(store.latest?.endDate)
            XCTAssertTrue(resetWasEmitted)
        }
    }

    func testRestartCycleReturnsEveryPhaseAndSessionToStoppedFocusOneAndPersists() {
        for phase in Phase.allCases {
            for sessionIndex in 1...TimerSettings.classicSessionsPerCycle {
                let clock = TestDateProvider(now: Date(timeIntervalSinceReferenceDate: 1_000))
                let store = TestTimerStateStore(snapshot: TimerSnapshot(
                    phase: phase,
                    status: .paused,
                    sessionIndex: sessionIndex,
                    endDate: nil,
                    pausedRemaining: 37
                ))
                let engine = makeEngine(clock: clock, store: store, autoStartNext: false)

                engine.restartCycle()

                XCTAssertEqual(engine.phase, .focus, "From \(phase), session \(sessionIndex)")
                XCTAssertEqual(engine.sessionIndex, 1, "From \(phase), session \(sessionIndex)")
                XCTAssertEqual(engine.status, .idle, "From \(phase), session \(sessionIndex)")
                XCTAssertEqual(engine.remainingSeconds, 120, "From \(phase), session \(sessionIndex)")
                XCTAssertEqual(store.latest?.phase, .focus)
                XCTAssertEqual(store.latest?.sessionIndex, 1)
                XCTAssertEqual(store.latest?.status, .idle)
                XCTAssertNil(store.latest?.endDate)
                XCTAssertNil(store.latest?.pausedRemaining)
            }
        }
    }

    func testCompletionIsDetectedWithoutSleeping() {
        let clock = TestDateProvider(now: Date(timeIntervalSinceReferenceDate: 1_000))
        let engine = makeEngine(clock: clock)
        var completionCount = 0
        engine.onPhaseCompleted = { completionCount += 1 }

        engine.start()
        clock.now = clock.now.addingTimeInterval(121)
        engine.recomputeRemaining()
        XCTAssertEqual(engine.remainingSeconds, 0)
        XCTAssertEqual(engine.status, .running)

        engine.checkForCompletion()
        XCTAssertEqual(engine.status, .complete)
        XCTAssertEqual(completionCount, 1)
    }

    func testSkipWaitsWhenNoPhaseIsActiveButStartNextStartsTheNextPhase() {
        let clock = TestDateProvider(now: Date(timeIntervalSinceReferenceDate: 1_000))
        let engine = makeEngine(clock: clock)

        engine.onSkip()
        XCTAssertEqual(engine.phase, .shortBreak)
        XCTAssertEqual(engine.status, .idle)
        XCTAssertEqual(engine.remainingSeconds, 60)

        let anotherEngine = makeEngine(clock: clock)
        anotherEngine.onStartNext()
        XCTAssertEqual(anotherEngine.phase, .shortBreak)
        XCTAssertEqual(anotherEngine.status, .running)
        XCTAssertEqual(anotherEngine.remainingSeconds, 60)
    }

    func testInitRestoresRunningSnapshotWithoutDeadlineAsIdle() {
        let clock = TestDateProvider(now: Date(timeIntervalSinceReferenceDate: 1_000))
        let store = TestTimerStateStore(snapshot: TimerSnapshot(
            phase: .shortBreak,
            status: .running,
            sessionIndex: 2,
            endDate: nil,
            pausedRemaining: 17
        ))

        let engine = makeEngine(clock: clock, store: store)

        XCTAssertEqual(engine.state, .idle)
        XCTAssertEqual(engine.status, .idle)
        XCTAssertEqual(engine.phase, .shortBreak)
        XCTAssertEqual(engine.sessionIndex, 2)
        XCTAssertEqual(engine.remainingSeconds, 60)
        XCTAssertEqual(engine.currentRenderState, .idle(phaseDurationSeconds: 60))

        engine.start()
        XCTAssertEqual(store.latest?.status, .running)
        XCTAssertEqual(store.latest?.endDate, clock.now.addingTimeInterval(60))
        XCTAssertNil(store.latest?.pausedRemaining)
    }

    func testInitRestoresIdleDurationFromProviderIgnoringStaleSnapshotFields() {
        let clock = TestDateProvider(now: Date(timeIntervalSinceReferenceDate: 1_000))
        let store = TestTimerStateStore(snapshot: TimerSnapshot(
            phase: .longBreak,
            status: .idle,
            sessionIndex: 4,
            endDate: clock.now.addingTimeInterval(500),
            pausedRemaining: 17
        ))

        let engine = makeEngine(clock: clock, store: store)
        clock.now = clock.now.addingTimeInterval(1_000)
        engine.recomputeRemaining()
        engine.checkForCompletion()

        XCTAssertEqual(engine.state, .idle)
        XCTAssertEqual(engine.status, .idle)
        XCTAssertEqual(engine.remainingSeconds, 180)
        XCTAssertEqual(engine.currentRenderState, .idle(phaseDurationSeconds: 180))
    }

    func testInitRestoresPausedSnapshotWithoutRemainingTimeAsIdle() {
        let clock = TestDateProvider(now: Date(timeIntervalSinceReferenceDate: 1_000))
        let store = TestTimerStateStore(snapshot: TimerSnapshot(
            phase: .focus,
            status: .paused,
            sessionIndex: 3,
            endDate: nil,
            pausedRemaining: nil
        ))

        let engine = makeEngine(clock: clock, store: store)

        XCTAssertEqual(engine.state, .idle)
        XCTAssertEqual(engine.remainingSeconds, 120)
        XCTAssertEqual(engine.currentRenderState, .idle(phaseDurationSeconds: 120))
    }

    func testInitRestoresExpiredRunningSnapshotAsComplete() {
        let now = Date(timeIntervalSinceReferenceDate: 1_000)
        let clock = TestDateProvider(now: now)
        let store = TestTimerStateStore(snapshot: TimerSnapshot(
            phase: .focus,
            status: .running,
            sessionIndex: 2,
            endDate: now.addingTimeInterval(-3),
            pausedRemaining: nil
        ))

        let engine = makeEngine(clock: clock, store: store, autoStartNext: false)

        XCTAssertEqual(engine.status, .complete)
        XCTAssertEqual(engine.phase, .focus)
        XCTAssertEqual(engine.sessionIndex, 2)
        XCTAssertEqual(engine.remainingSeconds, 0)
    }

    func testInitExpiredSnapshotInvokesCompletionCallback() {
        let now = Date(timeIntervalSinceReferenceDate: 1_000)
        let clock = TestDateProvider(now: now)
        let store = TestTimerStateStore(snapshot: TimerSnapshot(
            phase: .focus,
            status: .running,
            sessionIndex: 2,
            endDate: now.addingTimeInterval(-3),
            pausedRemaining: nil
        ))
        var completionCount = 0

        let engine = TimerEngine(
            durationProvider: TestDurationProvider(autoStartNext: false),
            dateProvider: clock,
            persister: store,
            onPhaseCompleted: { completionCount += 1 }
        )

        XCTAssertEqual(engine.status, .complete)
        #if os(macOS)
        XCTAssertEqual(completionCount, 1)
        #else
        XCTAssertEqual(completionCount, 0)
        #endif
    }

    func testInitExpiredSnapshotPublishesCompletedStateChange() {
        let now = Date(timeIntervalSinceReferenceDate: 1_000)
        let clock = TestDateProvider(now: now)
        let store = TestTimerStateStore(snapshot: TimerSnapshot(
            phase: .focus,
            status: .running,
            sessionIndex: 2,
            endDate: now.addingTimeInterval(-3),
            pausedRemaining: nil
        ))
        var received: (Phase, Int, RenderState, TimerEngine.TransitionKind)?

        let engine = TimerEngine(
            durationProvider: TestDurationProvider(autoStartNext: false),
            dateProvider: clock,
            persister: store,
            onStateChange: { state, kind in
                received = (state.phase, state.sessionIndex, state.render, kind)
            }
        )

        XCTAssertEqual(engine.status, .complete)
        XCTAssertEqual(received?.0, .focus)
        XCTAssertEqual(received?.1, 2)
        if case .complete? = received?.2 {
            // Expected snapshot-restore render state.
        } else {
            XCTFail("expired snapshot should publish a complete render state")
        }
        if case .reconciled? = received?.3 {
            // Expected missed-completion reconciliation.
        } else {
            XCTFail("expired snapshot should publish a reconciled transition")
        }
    }

    func testStateChangeHookPublishesEachTransitionRenderState() {
        let now = Date(timeIntervalSinceReferenceDate: 1_000)
        let clock = TestDateProvider(now: now)
        var events: [(TimerEngine.TransitionKind, TimerSyncState)] = []
        let engine = TimerEngine(
            durationProvider: TestDurationProvider(autoStartNext: false),
            dateProvider: clock,
            persister: TestTimerStateStore(),
            onStateChange: { state, kind in
                events.append((kind, state))
            }
        )

        engine.start()
        XCTAssertEqual(events[0].1.phase, .focus)
        XCTAssertEqual(events[0].1.sessionIndex, 1)
        XCTAssertEqual(events[0].1.sessionsPerCycle, 4)
        XCTAssertEqual(events[0].1.cycleRules, engine.cycleRules)
        XCTAssertEqual(events[0].1.continuesAutomatically, false)
        XCTAssertEqual(events[0].1.upcomingBoundaries, engine.upcomingBoundaries)
        guard case let .running(phaseStart, phaseEnd) = events[0].1.render else {
            return XCTFail("start should publish a running render state")
        }
        XCTAssertEqual(phaseStart, now)
        XCTAssertEqual(phaseEnd, now.addingTimeInterval(120))

        clock.now = now.addingTimeInterval(30)
        engine.pause()
        guard case let .paused(remaining, duration) = events[1].1.render else {
            return XCTFail("pause should publish a paused render state")
        }
        XCTAssertEqual(remaining, 90)
        XCTAssertEqual(duration, 120)

        clock.now = now.addingTimeInterval(100)
        engine.resume()
        guard case let .running(resumedStart, resumedEnd) = events[2].1.render else {
            return XCTFail("resume should publish a running render state")
        }
        XCTAssertEqual(resumedStart, now.addingTimeInterval(70))
        XCTAssertEqual(resumedEnd, now.addingTimeInterval(190))

        engine.onReset()
        guard case let .idle(durationAfterReset) = events[3].1.render else {
            return XCTFail("reset should publish an idle render state")
        }
        XCTAssertEqual(durationAfterReset, 120)

        engine.onSkip()
        guard case let .idle(durationAfterSkip) = events[4].1.render else {
            return XCTFail("skip should publish an idle render state")
        }
        XCTAssertEqual(durationAfterSkip, 60)

        engine.onStartNext()
        guard case let .running(nextStart, nextEnd) = events[5].1.render else {
            return XCTFail("start-next should publish a running render state")
        }
        XCTAssertEqual(nextStart, clock.now)
        XCTAssertEqual(nextEnd, clock.now.addingTimeInterval(120))

        clock.now = nextEnd.addingTimeInterval(1)
        engine.checkForCompletion()
        guard case .complete = events[6].1.render else {
            return XCTFail("completion should publish a complete render state")
        }
        let kinds = events.map { event in
            switch event.0 {
            case .started: "started"
            case .resumed: "resumed"
            case .paused: "paused"
            case .completed: "completed"
            case .skipped: "skipped"
            case .startedNext: "startedNext"
            case .reset: "reset"
            case .reconciled: "reconciled"
            case .reanchored: "reanchored"
            }
        }
        XCTAssertEqual(kinds, ["started", "paused", "resumed", "reset", "skipped", "startedNext", "completed"])
    }

    func testInitExpiredSnapshotRespectsDisabledAutoAdvance() {
        let now = Date(timeIntervalSinceReferenceDate: 1_000)
        let clock = TestDateProvider(now: now)
        let store = TestTimerStateStore(snapshot: TimerSnapshot(
            phase: .shortBreak,
            status: .running,
            sessionIndex: 2,
            endDate: now.addingTimeInterval(-3),
            pausedRemaining: nil
        ))

        let engine = TimerEngine(
            durationProvider: TestDurationProvider(autoStartNext: false),
            dateProvider: clock,
            persister: store
        )

        XCTAssertEqual(engine.status, .complete)
        XCTAssertEqual(engine.phase, .shortBreak)
        XCTAssertEqual(engine.status, .complete)
        XCTAssertEqual(engine.phase, .shortBreak)
    }

    func testInitRestoresPausedAndIdleSnapshots() {
        let clock = TestDateProvider(now: Date(timeIntervalSinceReferenceDate: 1_000))
        let pausedStore = TestTimerStateStore(snapshot: TimerSnapshot(
            phase: .shortBreak,
            status: .paused,
            sessionIndex: 3,
            endDate: nil,
            pausedRemaining: 42
        ))
        let pausedEngine = makeEngine(clock: clock, store: pausedStore)
        XCTAssertEqual(pausedEngine.status, .paused)
        XCTAssertEqual(pausedEngine.phase, .shortBreak)
        XCTAssertEqual(pausedEngine.sessionIndex, 3)
        XCTAssertEqual(pausedEngine.remainingSeconds, 42)

        let idleStore = TestTimerStateStore(snapshot: TimerSnapshot(
            phase: .longBreak,
            status: .idle,
            sessionIndex: 4,
            endDate: nil,
            pausedRemaining: 180
        ))
        let idleEngine = makeEngine(clock: clock, store: idleStore)
        XCTAssertEqual(idleEngine.status, .idle)
        XCTAssertEqual(idleEngine.phase, .longBreak)
        XCTAssertEqual(idleEngine.sessionIndex, 4)
        XCTAssertEqual(idleEngine.remainingSeconds, 180)
    }

    func testAutoAdvanceGuardsAndSuccessPath() async {
        let now = Date(timeIntervalSinceReferenceDate: 1_000)

        let disabledClock = TestDateProvider(now: now)
        let disabledDelay = ManualAutoAdvanceDelay()
        let disabledEngine = makeEngine(clock: disabledClock, autoAdvanceDelay: disabledDelay, autoStartNext: false)
        disabledEngine.start()
        disabledClock.now = now.addingTimeInterval(121)
        disabledEngine.recomputeRemaining()
        disabledEngine.checkForCompletion()
        XCTAssertEqual(disabledEngine.status, .complete)
        let disabledCallCount = disabledDelay.currentCallCount()
        XCTAssertEqual(disabledCallCount, 0)

        let longBreakClock = TestDateProvider(now: now)
        let longBreakStore = TestTimerStateStore(snapshot: TimerSnapshot(
            phase: .longBreak,
            status: .running,
            sessionIndex: 4,
            endDate: now.addingTimeInterval(-3),
            pausedRemaining: nil
        ))
        let longBreakDelay = ManualAutoAdvanceDelay()
        let longBreakEngine = makeEngine(clock: longBreakClock, store: longBreakStore, autoAdvanceDelay: longBreakDelay)
        XCTAssertEqual(longBreakEngine.status, .complete)
        XCTAssertEqual(longBreakEngine.phase, .longBreak)
        XCTAssertFalse(longBreakEngine.isAutoAdvancePending)
        let longBreakCallCount = longBreakDelay.currentCallCount()
        XCTAssertEqual(longBreakCallCount, 0)

        let enabledClock = TestDateProvider(now: now)
        let enabledDelay = ManualAutoAdvanceDelay()
        let startedNext = expectation(description: "the injected delay releases the next phase")
        let enabledEngine = TimerEngine(
            durationProvider: TestDurationProvider(),
            dateProvider: enabledClock,
            persister: TestTimerStateStore(),
            autoAdvanceDelay: enabledDelay,
            onStateChange: { _, kind in
                if case .startedNext = kind { startedNext.fulfill() }
            }
        )
        enabledEngine.start()
        enabledClock.now = now.addingTimeInterval(121)
        enabledEngine.recomputeRemaining()
        enabledEngine.checkForCompletion()
        await enabledDelay.waitForCallCount(1)
        XCTAssertTrue(enabledEngine.isAutoAdvancePending)
        enabledDelay.resumeNext()
        await fulfillment(of: [startedNext], timeout: 2)
        XCTAssertEqual(enabledEngine.status, .running)
        XCTAssertEqual(enabledEngine.phase, .shortBreak)
        XCTAssertEqual(enabledEngine.remainingSeconds, 59)
        XCTAssertEqual(enabledEngine.currentRenderState, .running(
            phaseStart: now.addingTimeInterval(120),
            phaseEnd: now.addingTimeInterval(180)
        ))
        XCTAssertFalse(enabledEngine.isAutoAdvancePending)
    }

    func testAutomaticAdvancePersistsPreviousEndDateAndKeepsTheNextPhaseAnchored() async {
        let start = Date(timeIntervalSinceReferenceDate: 1_000)
        let clock = TestDateProvider(now: start)
        let store = TestTimerStateStore()
        let delay = ManualAutoAdvanceDelay()
        let engine = makeEngine(clock: clock, store: store, autoAdvanceDelay: delay)
        engine.start()
        guard case .running(_, let phaseEnd) = engine.state else {
            return XCTFail("Focus should be running")
        }

        clock.now = phaseEnd.addingTimeInterval(1)
        engine.checkForCompletion()
        await delay.waitForCallCount(1)

        XCTAssertEqual(store.latest?.status, .complete)
        XCTAssertEqual(store.latest?.endDate, phaseEnd)
        delay.resumeNext()
        for _ in 0..<10_000 where engine.phase != .shortBreak { await Task.yield() }

        XCTAssertEqual(engine.phase, .shortBreak)
        XCTAssertEqual(engine.status, .running)
        XCTAssertEqual(engine.currentRenderState, .running(
            phaseStart: phaseEnd,
            phaseEnd: phaseEnd.addingTimeInterval(60)
        ))
        XCTAssertEqual(engine.remainingSeconds, 59)
    }

    func testRestoredPendingAutomaticAdvanceContinuesFromSavedEndDate() {
        let phaseEnd = Date(timeIntervalSinceReferenceDate: 1_120)
        let clock = TestDateProvider(now: phaseEnd.addingTimeInterval(10))
        let store = TestTimerStateStore(snapshot: TimerSnapshot(
            phase: .focus,
            status: .complete,
            sessionIndex: 1,
            endDate: phaseEnd,
            pausedRemaining: nil
        ))

        let engine = makeEngine(clock: clock, store: store)

        XCTAssertEqual(engine.phase, .shortBreak)
        XCTAssertEqual(engine.status, .running)
        XCTAssertEqual(engine.remainingSeconds, 50)
        XCTAssertEqual(engine.currentRenderState, .running(
            phaseStart: phaseEnd,
            phaseEnd: phaseEnd.addingTimeInterval(60)
        ))
    }

    func testMissedBoundaryWalkLandsInCurrentPhaseWithOriginalDeadline() {
        let now = Date(timeIntervalSinceReferenceDate: 1_000)
        let clock = TestDateProvider(now: now)
        let snapshot = TimerSnapshot(
            phase: .focus,
            status: .running,
            sessionIndex: 1,
            endDate: now.addingTimeInterval(-30),
            pausedRemaining: nil
        )
        var events: [TimerEngine.TransitionKind] = []
        var completionCount = 0
        let engine = TimerEngine(
            durationProvider: TestDurationProvider(),
            dateProvider: clock,
            persister: TestTimerStateStore(snapshot: snapshot),
            onPhaseCompleted: { completionCount += 1 },
            onStateChange: { _, kind in events.append(kind) }
        )

        XCTAssertEqual(engine.phase, .shortBreak)
        XCTAssertEqual(engine.sessionIndex, 1)
        XCTAssertEqual(engine.state, .running(phaseDuration: 60, endDate: now.addingTimeInterval(30)))
        XCTAssertEqual(engine.remainingSeconds, 30)
        XCTAssertEqual(events.count, 1)
        if case .reconciled = events[0] {} else { XCTFail("catch-up should publish one reconciled event") }
        #if os(macOS)
        XCTAssertEqual(completionCount, 1, "macOS plays completion feedback once when it catches up")
        #else
        XCTAssertEqual(completionCount, 0, "iOS leaves missed-boundary feedback to the scheduled notifications")
        #endif
    }

    func testMissedBoundariesWalkAcrossSessionsAndStopAtLongBreak() {
        let now = Date(timeIntervalSinceReferenceDate: 1_000)
        let clock = TestDateProvider(now: now)
        let engine = TimerEngine(
            durationProvider: TestDurationProvider(),
            dateProvider: clock,
            persister: TestTimerStateStore(snapshot: TimerSnapshot(
                phase: .focus,
                status: .running,
                sessionIndex: 1,
                endDate: now.addingTimeInterval(-300),
                pausedRemaining: nil
            ))
        )
        XCTAssertEqual(engine.phase, .focus)
        XCTAssertEqual(engine.sessionIndex, 3)
        XCTAssertEqual(engine.state, .running(phaseDuration: 120, endDate: now.addingTimeInterval(60)))

        let longBreakNow = now.addingTimeInterval(600)
        let longBreakEngine = TimerEngine(
            durationProvider: TestDurationProvider(),
            dateProvider: TestDateProvider(now: longBreakNow),
            persister: TestTimerStateStore(snapshot: TimerSnapshot(
                phase: .focus,
                status: .running,
                sessionIndex: 4,
                endDate: now,
                pausedRemaining: nil
            ))
        )
        XCTAssertEqual(longBreakEngine.phase, .longBreak)
        XCTAssertEqual(longBreakEngine.sessionIndex, 4)
        XCTAssertEqual(longBreakEngine.status, .complete)
    }

    func testMissedBoundaryWithAutoAdvanceDisabledCompletesCurrentPhaseOnly() {
        let now = Date(timeIntervalSinceReferenceDate: 1_000)
        let engine = TimerEngine(
            durationProvider: TestDurationProvider(autoStartNext: false),
            dateProvider: TestDateProvider(now: now),
            persister: TestTimerStateStore(snapshot: TimerSnapshot(
                phase: .focus,
                status: .running,
                sessionIndex: 2,
                endDate: now.addingTimeInterval(-30),
                pausedRemaining: nil
            ))
        )

        XCTAssertEqual(engine.phase, .focus)
        XCTAssertEqual(engine.sessionIndex, 2)
        XCTAssertEqual(engine.status, .complete)
    }

    func testLateCompletionWithinToleranceUsesTheLiveCompletionPath() {
        let now = Date(timeIntervalSinceReferenceDate: 1_000)
        let clock = TestDateProvider(now: now)
        var events: [TimerEngine.TransitionKind] = []
        let engine = makeEngine(clock: clock, autoStartNext: false)
        engine.onStateChange = { _, kind in events.append(kind) }
        engine.start()
        clock.now = now.addingTimeInterval(121.9)
        engine.checkForCompletion()

        XCTAssertEqual(engine.status, .complete)
        XCTAssertEqual(events.count, 2)
        if case .started = events[0], case .completed = events[1] {} else {
            XCTFail("within-tolerance completion should retain the normal started/completed events")
        }
    }

    func testUpcomingBoundariesStopAfterLongBreakOrWhenAutoStartDisabled() {
        let now = Date(timeIntervalSinceReferenceDate: 1_000)
        let clock = TestDateProvider(now: now)
        let durationProvider = TestDurationProvider()
        let engine = makeEngine(clock: clock, durationProvider: durationProvider)
        engine.start()

        XCTAssertEqual(engine.upcomingBoundaries.map(\.phase), [
            .focus, .shortBreak, .focus, .shortBreak, .focus,
            .shortBreak, .focus, .longBreak
        ])
        XCTAssertEqual(engine.upcomingBoundaries.map(\.phaseEnd), [
            now.addingTimeInterval(120), now.addingTimeInterval(180),
            now.addingTimeInterval(300), now.addingTimeInterval(360),
            now.addingTimeInterval(480), now.addingTimeInterval(540),
            now.addingTimeInterval(660), now.addingTimeInterval(840)
        ])
        XCTAssertEqual(engine.upcomingBoundaries.count, 8)

        durationProvider.autoStartNext = false
        XCTAssertEqual(engine.upcomingBoundaries.count, 1)
    }

    func testCatchUpLandsOnTheSameScheduleBoundaryUsedForNotifications() {
        let start = Date(timeIntervalSinceReferenceDate: 1_000)
        let clock = TestDateProvider(now: start)
        let engine = makeEngine(clock: clock)
        engine.start()
        let schedule = engine.upcomingBoundaries
        XCTAssertEqual(schedule.map(\.phase), [.focus, .shortBreak, .focus, .shortBreak, .focus, .shortBreak, .focus, .longBreak])

        clock.now = schedule[0].phaseEnd.addingTimeInterval(30)
        engine.checkForCompletion()

        XCTAssertEqual(engine.phase, schedule[1].phase)
        XCTAssertEqual(engine.sessionIndex, schedule[1].sessionIndex)
        XCTAssertEqual(engine.status, .running)
        XCTAssertEqual(engine.upcomingBoundaries, Array(schedule.dropFirst()))
    }

    private func makeEngine(
        clock: TestDateProvider,
        store: TestTimerStateStore = TestTimerStateStore(),
        autoAdvanceDelay: any AutoAdvanceDelaying = SystemAutoAdvanceDelay(),
        autoStartNext: Bool = true,
        durationProvider: TestDurationProvider? = nil
    ) -> TimerEngine {
        TimerEngine(
            durationProvider: durationProvider ?? TestDurationProvider(autoStartNext: autoStartNext),
            dateProvider: clock,
            persister: store,
            autoAdvanceDelay: autoAdvanceDelay
        )
    }
}

nonisolated private final class ManualAutoAdvanceDelay: AutoAdvanceDelaying, @unchecked Sendable {
    private let lock = NSLock()
    private var callCount = 0
    private var cancellationCount = 0
    private var continuations: [CheckedContinuation<Void, Error>] = []

    func wait() async throws {
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let cancelled = lock.withLock {
                    callCount += 1
                    if Task.isCancelled {
                        cancellationCount += 1
                        return true
                    }
                    continuations.append(continuation)
                    return false
                }
                if cancelled { continuation.resume(throwing: CancellationError()) }
            }
        } onCancel: {
            self.cancelNextWaiter()
        }
    }

    func currentCallCount() -> Int { lock.withLock { callCount } }
    func currentCancellationCount() -> Int { lock.withLock { cancellationCount } }

    func waitForCallCount(_ expected: Int) async {
        for _ in 0..<10_000 {
            if currentCallCount() >= expected { return }
            await Task.yield()
        }
        XCTFail("Timed out waiting for injected delay")
    }

    func waitForCancellationCount(_ expected: Int) async {
        for _ in 0..<10_000 {
            if currentCancellationCount() >= expected { return }
            await Task.yield()
        }
        XCTFail("Timed out waiting for delay cancellation")
    }

    func resumeNext() {
        let continuation = lock.withLock { continuations.isEmpty ? nil : continuations.removeFirst() }
        continuation?.resume()
    }

    private func cancelNextWaiter() {
        let continuation = lock.withLock { () -> CheckedContinuation<Void, Error>? in
            cancellationCount += 1
            return continuations.isEmpty ? nil : continuations.removeFirst()
        }
        continuation?.resume(throwing: CancellationError())
    }
}
