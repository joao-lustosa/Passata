#if canImport(ActivityKit) && !os(macOS)
import ActivityKit
#endif
import Foundation
import XCTest
@testable import Passata

private struct PhaseOccurrence: Hashable {
    let phase: Phase
    let sessionIndex: Int

    init(phase: Phase, sessionIndex: Int) {
        self.phase = phase
        self.sessionIndex = sessionIndex
    }

    init(_ boundary: PhaseBoundary) {
        self.init(phase: boundary.phase, sessionIndex: boundary.sessionIndex)
    }
}

#if canImport(ActivityKit) && !os(macOS)
@MainActor
final class LiveActivityControllerTests: XCTestCase {
    func testLimitedStorePreservesCoverageAcrossStartPhaseChangesAndRefreshes() async throws {
        let durations = PhaseDurations(focusSeconds: 60, shortBreakSeconds: 30, longBreakSeconds: 60)
        let rulesFor: (Int) -> CycleRules = { sessions in
            CycleRules(sessionsPerCycle: sessions, autoStartBreaks: true, autoStartFocus: true)
        }

        for sessionsPerCycle in [4, 6] {
            for activityLimit in [3, 5, 8] {
                let start = Date.now.addingTimeInterval(-1)
                let fullSchedule = PhaseSchedule(
                    startingPhase: .focus,
                    sessionIndex: 1,
                    firstPhaseEnd: start.addingTimeInterval(TimeInterval(durations.focusSeconds)),
                    rules: rulesFor(sessionsPerCycle),
                    durations: durations
                )
                let publisher = RecordingLiveActivityPublisher(maximumActivityCount: activityLimit)
                let startController = LiveActivityController(
                    publisher: publisher,
                    cancellationWaiter: RecordingLiveActivityCancellationWaiter()
                )

                startController.submit(
                    phase: .focus,
                    sessionIndex: 1,
                    sessionsPerCycle: sessionsPerCycle,
                    render: .running(phaseStart: start, phaseEnd: fullSchedule.boundaries[0].phaseEnd),
                    kind: .started,
                    continuesAutomatically: true,
                    cycleRules: rulesFor(sessionsPerCycle),
                    upcomingBoundaries: fullSchedule.boundaries
                )
                await startController.flush()
                let startCoverage = Set(
                    fullSchedule.boundaries
                        .prefix(activityLimit * 2)
                        .map(PhaseOccurrence.init)
                )
                assertDevelopCoverage(
                    in: publisher.snapshot().activities,
                    upcomingBoundaries: fullSchedule.boundaries,
                    baselineOccurrences: startCoverage,
                    context: "after Start, \(sessionsPerCycle) sessions, limit \(activityLimit)"
                )

                for boundaryIndex in fullSchedule.boundaries.indices {
                    let phaseStart = boundaryIndex == 0
                        ? start
                        : fullSchedule.boundaries[boundaryIndex - 1].phaseEnd
                    let currentBoundary = fullSchedule.boundaries[boundaryIndex]
                    let remainingBoundaries = Array(fullSchedule.boundaries[boundaryIndex...])
                    publisher.activateOccurrence(
                        phase: currentBoundary.phase,
                        sessionIndex: currentBoundary.sessionIndex,
                        phaseStart: phaseStart
                    )
                    let render = RenderState.running(phaseStart: phaseStart, phaseEnd: currentBoundary.phaseEnd)
                    let coverageBeforeBoundary = coveredOccurrences(
                        in: publisher.snapshot().activities,
                        upcomingBoundaries: remainingBoundaries
                    )
                    let planAtBoundary = LiveActivityPlanner.plan(
                        phase: currentBoundary.phase,
                        sessionIndex: currentBoundary.sessionIndex,
                        sessionsPerCycle: sessionsPerCycle,
                        render: render,
                        cycleRules: rulesFor(sessionsPerCycle),
                        upcomingBoundaries: remainingBoundaries,
                        activities: publisher.snapshot().activities,
                        now: Date.now
                    )
                    let shouldRefuseBoundaryBooking = !planAtBoundary.futureCardsToBook.isEmpty
                    let visibilityRefusalsBeforeBoundary = publisher.snapshot().visibilityRefusalCount
                    if shouldRefuseBoundaryBooking {
                        publisher.refuseNextRequestForVisibility()
                    }
                    let boundaryController = LiveActivityController(
                        publisher: publisher,
                        cancellationWaiter: RecordingLiveActivityCancellationWaiter()
                    )
                    boundaryController.submit(
                        phase: currentBoundary.phase,
                        sessionIndex: currentBoundary.sessionIndex,
                        sessionsPerCycle: sessionsPerCycle,
                        render: render,
                        kind: .reconciled,
                        continuesAutomatically: true,
                        cycleRules: rulesFor(sessionsPerCycle),
                        upcomingBoundaries: remainingBoundaries
                    )
                    await boundaryController.flush()
                    let boundarySnapshot = publisher.snapshot()
                    if shouldRefuseBoundaryBooking {
                        XCTAssertEqual(
                            boundarySnapshot.visibilityRefusalCount,
                            visibilityRefusalsBeforeBoundary + 1,
                            "The phase reconciliation should encounter the visibility refusal before any refresh."
                        )
                    }
                    let coverageAfterBoundary = coveredOccurrences(
                        in: boundarySnapshot.activities,
                        upcomingBoundaries: remainingBoundaries
                    )
                    XCTAssertTrue(
                        coverageBeforeBoundary.isSubset(of: coverageAfterBoundary),
                        "Phase reconciliation with booking refused for visibility lost coverage before refresh at boundary \(boundaryIndex), \(sessionsPerCycle) sessions, limit \(activityLimit)."
                    )

                    let reopenController = LiveActivityController(
                        publisher: publisher,
                        cancellationWaiter: RecordingLiveActivityCancellationWaiter()
                    )

                    await reopenController.reconcileForTesting(
                        phase: currentBoundary.phase,
                        sessionIndex: currentBoundary.sessionIndex,
                        sessionsPerCycle: sessionsPerCycle,
                        status: .running,
                        render: render,
                        cycleRules: rulesFor(sessionsPerCycle),
                        upcomingBoundaries: remainingBoundaries
                    )
                    assertDevelopCoverage(
                        in: publisher.snapshot().activities,
                        upcomingBoundaries: remainingBoundaries,
                        baselineOccurrences: startCoverage,
                        context: "after reopen at boundary \(boundaryIndex), \(sessionsPerCycle) sessions, limit \(activityLimit)"
                    )

                    await reopenController.reconcileForBackgroundRefresh(
                        phase: currentBoundary.phase,
                        sessionIndex: currentBoundary.sessionIndex,
                        sessionsPerCycle: sessionsPerCycle,
                        render: render,
                        cycleRules: rulesFor(sessionsPerCycle),
                        upcomingBoundaries: remainingBoundaries
                    )
                    assertDevelopCoverage(
                        in: publisher.snapshot().activities,
                        upcomingBoundaries: remainingBoundaries,
                        baselineOccurrences: startCoverage,
                        context: "after background refresh at boundary \(boundaryIndex), \(sessionsPerCycle) sessions, limit \(activityLimit)"
                    )
                }
            }
        }
    }

    private func assertDevelopCoverage(
        in activities: [LiveActivityActivitySnapshot],
        upcomingBoundaries: [PhaseBoundary],
        baselineOccurrences: Set<PhaseOccurrence>,
        context: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let coveredOccurrences = coveredOccurrences(in: activities, upcomingBoundaries: upcomingBoundaries)
        let expectedBaseline = Set(upcomingBoundaries.map(PhaseOccurrence.init))
            .intersection(baselineOccurrences)
        let coveredDescription = coveredOccurrences
            .map { "\($0.phase.rawValue)-\($0.sessionIndex)" }
            .sorted()
            .joined(separator: ",")
        let cardDescription = activities
            .map { "\($0.lifecycle):\($0.card.phase.rawValue)-\($0.card.sessionIndex)->\($0.card.followUp.map(String.init(describing:)) ?? "nil")" }
            .joined(separator: ";")
        let expectedDescription = expectedBaseline
            .map { "\($0.phase.rawValue)-\($0.sessionIndex)" }
            .sorted()
            .joined(separator: ",")
        XCTAssertTrue(
            expectedBaseline.isSubset(of: coveredOccurrences),
            "Coverage fell below the develop start plan: \(context); covered [\(coveredDescription)] but expected [\(expectedDescription)]; cards [\(cardDescription)].",
            file: file,
            line: line
        )
    }

    private func coveredOccurrences(
        in activities: [LiveActivityActivitySnapshot],
        upcomingBoundaries: [PhaseBoundary]
    ) -> Set<PhaseOccurrence> {
        let expectedOccurrences = Set(upcomingBoundaries.map(PhaseOccurrence.init))
        var coveredOccurrences: Set<PhaseOccurrence> = []
        for activity in activities {
            let card = activity.card
            let ownOccurrence = PhaseOccurrence(phase: card.phase, sessionIndex: card.sessionIndex)
            if expectedOccurrences.contains(ownOccurrence) {
                coveredOccurrences.insert(ownOccurrence)
            }
            if case .phase(let phase, let sessionIndex, _, _) = card.followUp {
                let followUpOccurrence = PhaseOccurrence(phase: phase, sessionIndex: sessionIndex)
                if expectedOccurrences.contains(followUpOccurrence) {
                    coveredOccurrences.insert(followUpOccurrence)
                }
            }
        }
        return coveredOccurrences
    }

    func testLegacyActivityStateWithThemeDecodesWithoutTheRemovedField() throws {
        let state = PassataActivityAttributes.ContentState(
            phase: .focus,
            sessionIndex: 1,
            sessionsPerCycle: 4,
            render: .idle(phaseDurationSeconds: 1_500)
        )
        let encoded = try JSONEncoder().encode(state)
        var legacyObject = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        legacyObject["theme"] = "ocean"
        let legacyData = try JSONSerialization.data(withJSONObject: legacyObject)
        XCTAssertEqual(try JSONDecoder().decode(type(of: state), from: legacyData), state)
    }

    func testSkipEndsActivityAndStartRequestsANewOne() async {
        let publisher = RecordingLiveActivityPublisher()
        let controller = LiveActivityController(publisher: publisher)
        let clock = TestDateProvider()
        let engine = TimerEngine(
            durationProvider: TestDurationProvider(autoStartNext: false, durations: .classic),
            dateProvider: clock,
            persister: TestTimerStateStore(),
            onStateChange: { state, kind in
                controller.submit(state: state, kind: kind)
            }
        )

        engine.start()
        await controller.flush()
        engine.onSkip()
        engine.onSkip()
        engine.start()
        await controller.flush()
        guard publisher.snapshot().publications.count == 3 else {
            XCTFail("The activity must receive Start, end the skipped phase, and request the next Start.")
            return
        }

        let focusStart = clock.now
        let focusEnd = focusStart.addingTimeInterval(1500)
        let running = RenderState.running(phaseStart: focusStart, phaseEnd: focusEnd)
        XCTAssertEqual(engine.sessionIndex, 2)
        XCTAssertEqual(engine.currentRenderState, running)
        XCTAssertEqual(publisher.snapshot().requestCount, 2, "Start after Skip must request a fresh activity.")
        XCTAssertEqual(publisher.snapshot().publications[1], .init(
            action: "end",
            content: .init(phase: .focus, sessionIndex: 1, sessionsPerCycle: 4,
                           render: .running(phaseStart: focusStart, phaseEnd: focusStart.addingTimeInterval(1500)),
                           followUp: .waiting),
            staleDate: nil
        ))
        XCTAssertEqual(publisher.snapshot().publications[2], .init(
            action: "request",
            content: .init(phase: .focus, sessionIndex: 2, sessionsPerCycle: 4,
                           render: running, followUp: .waiting),
            staleDate: focusEnd
        ))

        clock.now = focusStart.addingTimeInterval(23)
        engine.recomputeRemaining()
        XCTAssertEqual(engine.remainingSeconds, 1477)
        XCTAssertEqual(engine.currentRenderState, running, "The payload must retain dates so the host can count down.")
        engine.pause()
        clock.now = clock.now.addingTimeInterval(14)
        engine.resume()
        engine.onReset()
        await controller.flush()
        let payloads = publisher.snapshot().publications
        guard payloads.count == 6 else {
            XCTFail("The activity must receive Pause, Resume, and Reset.")
            return
        }
        XCTAssertEqual(payloads[3], .init(
            action: "update",
            content: .init(phase: .focus, sessionIndex: 2, sessionsPerCycle: 4,
                           render: .paused(remainingSeconds: 1477, phaseDurationSeconds: 1500)),
            staleDate: nil
        ))
        XCTAssertEqual(payloads[4], .init(
            action: "update",
            content: .init(phase: .focus, sessionIndex: 2, sessionsPerCycle: 4,
                           render: .running(phaseStart: focusStart.addingTimeInterval(14),
                                            phaseEnd: focusEnd.addingTimeInterval(14)),
                           followUp: .waiting),
            staleDate: focusEnd.addingTimeInterval(14)
        ))
        XCTAssertEqual(payloads[5], .init(
            action: "end",
            content: .init(phase: .focus, sessionIndex: 2, sessionsPerCycle: 4,
                           render: .running(phaseStart: focusStart.addingTimeInterval(14),
                                            phaseEnd: focusEnd.addingTimeInterval(14)),
                           followUp: .waiting),
            staleDate: nil
        ))

        engine.start()
        await controller.flush()
        XCTAssertEqual(publisher.snapshot().requestCount, 3, "Skip and Reset each require a fresh activity on the next Start.")
        XCTAssertEqual(publisher.snapshot().publications.last, .init(
            action: "request",
            content: .init(phase: .focus, sessionIndex: 2, sessionsPerCycle: 4,
                           render: .running(phaseStart: clock.now, phaseEnd: clock.now.addingTimeInterval(1500)),
                           followUp: .waiting),
            staleDate: clock.now.addingTimeInterval(1500)
        ))
    }

    func testRestartCycleEndsTheLiveActivity() async {
        let publisher = RecordingLiveActivityPublisher()
        let controller = LiveActivityController(publisher: publisher)
        let clock = TestDateProvider()
        let initialState = TimerSnapshot(
            phase: .longBreak,
            status: .idle,
            sessionIndex: 4,
            endDate: nil,
            pausedRemaining: nil
        )
        let engine = TimerEngine(
            durationProvider: TestDurationProvider(autoStartNext: false, durations: .classic),
            dateProvider: clock,
            persister: TestTimerStateStore(snapshot: initialState),
            onStateChange: { state, kind in
                controller.submit(state: state, kind: kind)
            }
        )

        engine.start()
        await controller.flush()
        engine.restartCycle()
        await controller.flush()

        XCTAssertEqual(engine.phase, .focus)
        XCTAssertEqual(engine.sessionIndex, 1)
        XCTAssertEqual(engine.status, .idle)
        XCTAssertEqual(publisher.snapshot().publications.last, .init(
            action: "end",
            content: .init(phase: .longBreak, sessionIndex: 4, sessionsPerCycle: 4,
                           render: .running(phaseStart: clock.now,
                                            phaseEnd: clock.now.addingTimeInterval(
                                                TimeInterval(PhaseDurations.classic.seconds(for: .longBreak))
                                            )),
                           followUp: .complete),
            staleDate: nil
        ))
        let isActive = await publisher.hasActiveActivity()
        XCTAssertFalse(isActive)
    }

    func testReconciliationSkipsUpdateWhenVisibleCardAlreadyMatches() async {
        let publisher = RecordingLiveActivityPublisher()
        let controller = LiveActivityController(publisher: publisher)
        let phaseStart = Date(timeIntervalSinceReferenceDate: 100)
        let phaseEnd = Date(timeIntervalSinceReferenceDate: 220)
        let render = RenderState.running(phaseStart: phaseStart, phaseEnd: phaseEnd)
        let card = LiveActivityCardPlan(
            phase: .focus,
            sessionIndex: 1,
            sessionsPerCycle: 4,
            render: render,
            followUp: .waiting,
            relevanceDate: phaseStart
        )
        publisher.setActivities([LiveActivityActivitySnapshot(id: "matching-visible", lifecycle: .active, card: card)])

        await controller.reconcileForTesting(
            phase: .focus,
            sessionIndex: 1,
            sessionsPerCycle: 4,
            status: .running,
            render: render
        )

        XCTAssertEqual(publisher.snapshot().updateAttemptCount, 0)
        XCTAssertEqual(publisher.snapshot().requestCount, 0)
        XCTAssertEqual(publisher.snapshot().endCount, 0)
    }

    func testRequestFailureDoesNotStopQueuedPausedEvent() async {
        let publisher = RecordingLiveActivityPublisher(failNextRequest: true)
        let controller = LiveActivityController(publisher: publisher)
        let deadline = Date(timeIntervalSinceReferenceDate: 220)
        let running = RenderState.running(phaseStart: Date(timeIntervalSinceReferenceDate: 100), phaseEnd: deadline)
        let paused = RenderState.paused(remainingSeconds: 75, phaseDurationSeconds: 120)

        controller.submit(phase: .focus, sessionIndex: 2, render: running, kind: .started)
        await controller.flush()
        publisher.setActive(true)
        controller.submit(phase: .focus, sessionIndex: 2, render: paused, kind: .paused)
        await controller.flush()

        XCTAssertEqual(publisher.snapshot().requestFailureCount, 1)
        XCTAssertEqual(publisher.snapshot().updateCount, 1)
        let active = await publisher.hasActiveActivity()
        XCTAssertTrue(active)
        XCTAssertEqual(publisher.snapshot().publications, [
            .init(action: "request", content: .init(phase: .focus, sessionIndex: 2, sessionsPerCycle: 4, render: running,
                                                      followUp: .waiting), staleDate: deadline),
            .init(action: "update", content: .init(phase: .focus, sessionIndex: 2, sessionsPerCycle: 4, render: paused), staleDate: nil)
        ])
    }

    func testBookedActivityAlertIsIndependentOfNotificationChoices() async {
        let start = Date(timeIntervalSinceReferenceDate: 100)
        let rules = CycleRules(sessionsPerCycle: 2)
        let schedule = PhaseSchedule(
            startingPhase: .focus,
            sessionIndex: 1,
            firstPhaseEnd: start.addingTimeInterval(30),
            rules: rules,
            durations: PhaseDurations(focusSeconds: 30, shortBreakSeconds: 10, longBreakSeconds: 20)
        )
        let running = RenderState.running(phaseStart: start, phaseEnd: start.addingTimeInterval(30))
        let categories: [PhaseNotificationKind] = [.focus, .breakCompletion, .cycle]

        for mask in 0..<8 {
            var choices = PhaseNotificationChoices()
            for (index, category) in categories.enumerated() {
                choices.setEnabled(mask & (1 << index) != 0, for: category)
            }
            let publisher = RecordingLiveActivityPublisher()
            let liveActivityController = LiveActivityController(publisher: publisher)
            let notifier = RecordingPhaseCompletionNotifier()
            let notificationController = PhaseCompletionController(notifier: notifier)

            liveActivityController.submit(
                phase: .focus,
                sessionIndex: 1,
                sessionsPerCycle: 2,
                render: running,
                kind: .started,
                continuesAutomatically: true,
                cycleRules: rules,
                upcomingBoundaries: schedule.boundaries
            )
            notificationController.submit(
                phase: .focus,
                sessionIndex: 1,
                sessionsPerCycle: 2,
                render: running,
                kind: .started,
                continuesAutomatically: true,
                upcomingBoundaries: schedule.boundaries,
                cycleRules: rules,
                notificationChoices: choices
            )

            await liveActivityController.flush()
            await notificationController.flush()

            XCTAssertEqual(
                publisher.snapshot().requestedAlertPhases,
                [nil, .focus, .shortBreak, .focus],
                "mask=\(mask)"
            )
            XCTAssertEqual(notifier.snapshot().scheduledChains.first?.2, choices, "mask=\(mask)")
        }
    }

    func testQueuedLaunchReconciliationCannotOverwriteLaterPause() async throws {
        let publisher = RecordingLiveActivityPublisher(active: true)
        publisher.suspendNextHasActiveLookup()
        let controller = LiveActivityController(publisher: publisher)
        let deadline = Date(timeIntervalSinceReferenceDate: 220)
        let running = RenderState.running(
            phaseStart: Date(timeIntervalSinceReferenceDate: 100),
            phaseEnd: deadline
        )
        let paused = RenderState.paused(remainingSeconds: 75, phaseDurationSeconds: 120)

        controller.submitLaunchReconciliation(
            phase: .focus,
            sessionIndex: 2,
            sessionsPerCycle: 4,
            status: .running,
            render: running
        )
        await waitForSuspendedFakeOperation { publisher.snapshot().activeLookupCount == 1 }
        controller.submit(phase: .focus, sessionIndex: 2, render: paused, kind: .paused)
        publisher.resumeSuspendedHasActiveLookup()
        await controller.flush()

        let publications = publisher.snapshot().publications
        XCTAssertEqual(publications.count, 2)
        XCTAssertEqual(publications[0].action, "update")
        XCTAssertEqual(publications[0].content?.render, running)
        XCTAssertEqual(publications[1].action, "update")
        XCTAssertEqual(publications[1].content?.render, paused)
    }

    func testFlushWaitsUntilPreviouslySubmittedActivityUpdateFinishes() async {
        let publisher = RecordingLiveActivityPublisher(active: true)
        publisher.suspendNextUpdate()
        let controller = LiveActivityController(publisher: publisher)
        controller.submit(
            phase: .focus,
            sessionIndex: 2,
            render: .paused(remainingSeconds: 75, phaseDurationSeconds: 120),
            kind: .paused
        )
        await waitForSuspendedFakeOperation { publisher.snapshot().updateSuspended }

        var flushCompleted = false
        let flushTask = Task {
            await controller.flush()
            flushCompleted = true
        }
        await Task.yield()
        XCTAssertFalse(flushCompleted)

        publisher.resumeSuspendedUpdate()
        await flushTask.value
        XCTAssertTrue(flushCompleted)
        XCTAssertEqual(publisher.snapshot().updateCount, 1)
    }

    func testRequestFailureAllowsLaterSubmittedStart() async {
        let publisher = RecordingLiveActivityPublisher(failNextRequest: true)
        let controller = LiveActivityController(publisher: publisher)
        let deadline = Date(timeIntervalSinceReferenceDate: 480)
        let running = RenderState.running(phaseStart: Date(timeIntervalSinceReferenceDate: 300), phaseEnd: deadline)
        let content = PassataActivityAttributes.ContentState(
            phase: .longBreak, sessionIndex: 4, sessionsPerCycle: 4, render: running, followUp: .complete
        )

        controller.submit(phase: .longBreak, sessionIndex: 4, render: running, kind: .started)
        await controller.flush()
        XCTAssertEqual(publisher.snapshot().requestFailureCount, 1)
        let activeAfterFailure = await publisher.hasActiveActivity()
        XCTAssertFalse(activeAfterFailure)

        controller.submit(phase: .longBreak, sessionIndex: 4, render: running, kind: .started)
        await controller.flush()
        let activeAfterRecovery = await publisher.hasActiveActivity()
        XCTAssertTrue(activeAfterRecovery)
        XCTAssertEqual(publisher.snapshot().requestFailureCount, 1)
        XCTAssertEqual(publisher.snapshot().publications, [
            .init(action: "request", content: content, staleDate: deadline),
            .init(action: "request", content: content, staleDate: deadline)
        ])
    }

    func testTransitionKindsMapToPublisherActionsInSubmissionOrder() async {
        let publisher = RecordingLiveActivityPublisher()
        let controller = LiveActivityController(publisher: publisher)
        let running = RenderState.running(
            phaseStart: Date(timeIntervalSinceReferenceDate: 100),
            phaseEnd: Date(timeIntervalSinceReferenceDate: 220)
        )
        let paused = RenderState.paused(remainingSeconds: 50, phaseDurationSeconds: 120)
        controller.submit(phase: .focus, sessionIndex: 1, render: running, kind: .started)

        controller.submit(phase: .focus, sessionIndex: 1, render: running, kind: .resumed)
        controller.submit(phase: .focus, sessionIndex: 1, render: running, kind: .reanchored)
        controller.submit(phase: .focus, sessionIndex: 1, render: paused, kind: .paused)
        controller.submit(phase: .focus, sessionIndex: 1, render: .complete, kind: .completed, continuesAutomatically: false)
        controller.submit(phase: .shortBreak, sessionIndex: 1, render: .idle(phaseDurationSeconds: 60), kind: .skipped)
        controller.submit(phase: .shortBreak, sessionIndex: 1, render: running, kind: .startedNext)
        controller.submit(phase: .shortBreak, sessionIndex: 1, render: .idle(phaseDurationSeconds: 60), kind: .reset)

        await controller.flush()
        XCTAssertEqual(publisher.snapshot().requestCount, 2)
        XCTAssertEqual(publisher.snapshot().updateCount, 1)
        XCTAssertEqual(publisher.snapshot().endCount, 2)
        XCTAssertEqual(
            publisher.snapshot().actions,
            ["request", "update", "end", "request", "end"]
        )
        let focusRunning = PassataActivityAttributes.ContentState(
            phase: .focus, sessionIndex: 1, sessionsPerCycle: 4, render: running, followUp: .waiting)
        let deadline = Date(timeIntervalSinceReferenceDate: 220)
        XCTAssertEqual(publisher.snapshot().publications, [
            .init(action: "request", content: focusRunning, staleDate: deadline),
            .init(action: "update", content: .init(phase: .focus, sessionIndex: 1, sessionsPerCycle: 4, render: paused), staleDate: nil),
            .init(action: "end", content: .init(phase: .focus, sessionIndex: 1, sessionsPerCycle: 4, render: paused), staleDate: nil),
            .init(action: "request", content: .init(phase: .shortBreak, sessionIndex: 1, sessionsPerCycle: 4, render: running,
                                                      followUp: .waiting), staleDate: deadline),
            .init(action: "end", content: .init(phase: .shortBreak, sessionIndex: 1, sessionsPerCycle: 4, render: running,
                                                 followUp: .waiting), staleDate: nil)
        ])
    }

    func testReconcileOnLaunchUsesExistingActivityState() async {
        let publisher = RecordingLiveActivityPublisher(active: true)
        let controller = LiveActivityController(publisher: publisher)

        await controller.reconcileForTesting(
            phase: .focus,
            sessionIndex: 1,
            status: .idle,
            render: .idle(phaseDurationSeconds: 120)
        )
        publisher.setActive(true)
        await controller.reconcileForTesting(
            phase: .focus,
            sessionIndex: 1,
            sessionsPerCycle: 4,
            status: .running,
            render: .running(
                phaseStart: Date(timeIntervalSinceReferenceDate: 100),
                phaseEnd: Date(timeIntervalSinceReferenceDate: 220)
            )
        )
        XCTAssertEqual(publisher.snapshot().updateCount, 1)
        XCTAssertEqual(publisher.snapshot().publications, [
            .init(action: "end", content: .init(phase: .focus, sessionIndex: 1, sessionsPerCycle: 4,
                                             render: .running(phaseStart: Date(timeIntervalSinceReferenceDate: 100),
                                                              phaseEnd: Date(timeIntervalSinceReferenceDate: 220))), staleDate: nil),
            .init(action: "update", content: .init(phase: .focus, sessionIndex: 1, sessionsPerCycle: 4,
                                                render: .running(phaseStart: Date(timeIntervalSinceReferenceDate: 100),
                                                                 phaseEnd: Date(timeIntervalSinceReferenceDate: 220)),
                                                followUp: .waiting),
                  staleDate: Date(timeIntervalSinceReferenceDate: 220))
        ])
    }

    func testLaunchReconciliationDuringShortBreakUsesPreviouslyBookedPhaseCards() async throws {
        let fixture = try shortBreakFixture()
        let publisher = RecordingLiveActivityPublisher()
        publisher.setActivities(fixture.activities)
        let controller = LiveActivityController(publisher: publisher)

        await controller.reconcileForTesting(
            phase: .shortBreak,
            sessionIndex: 1,
            sessionsPerCycle: 4,
            status: .running,
            render: fixture.currentRender,
            cycleRules: fixture.rules,
            upcomingBoundaries: fixture.upcomingBoundaries
        )

        let snapshot = publisher.snapshot()
        XCTAssertEqual(snapshot.endCount, 1, "The stale Focus card is ended after the pre-booked break becomes visible.")
        XCTAssertEqual(snapshot.updateCount, 0)
        XCTAssertEqual(snapshot.activityIDs, Array(fixture.activityIDs.dropFirst()))
        XCTAssertEqual(snapshot.activityIDs.first, "booked-0")
    }

    func testAppActivationDuringShortBreakUsesPreviouslyBookedPhaseCards() async throws {
        let fixture = try shortBreakFixture()
        let publisher = RecordingLiveActivityPublisher()
        publisher.setActivities(fixture.activities)
        let controller = LiveActivityController(publisher: publisher)

        await controller.reconcileWhenAppBecomesActive(
            phase: .shortBreak,
            sessionIndex: 1,
            sessionsPerCycle: 4,
            render: fixture.currentRender,
            cycleRules: fixture.rules,
            upcomingBoundaries: fixture.upcomingBoundaries
        )

        let snapshot = publisher.snapshot()
        XCTAssertEqual(snapshot.endCount, 1)
        XCTAssertEqual(snapshot.updateCount, 0)
        XCTAssertEqual(snapshot.activityIDs, Array(fixture.activityIDs.dropFirst()))
        XCTAssertEqual(snapshot.activityIDs.first, "booked-0")
    }

    func testOutdatedCardCommandDuringShortBreakKeepsPreviouslyBookedPhaseCards() async throws {
        let fixture = try shortBreakFixture()
        let publisher = RecordingLiveActivityPublisher()
        publisher.setActivities(fixture.activities)
        let controller = LiveActivityController(publisher: publisher)
        let clock = TestDateProvider()
        clock.now = fixture.breakStart.addingTimeInterval(10)
        let engine = TimerEngine(
            durationProvider: ShortBreakTestDurations(),
            dateProvider: clock,
            persister: TestTimerStateStore(snapshot: TimerSnapshot(
                phase: .shortBreak,
                status: .running,
                sessionIndex: 1,
                endDate: fixture.breakEnd,
                pausedRemaining: nil,
                phaseDuration: 60
            ))
        )
        engine.onStateChange = { state, kind in
            controller.submit(state: state, kind: kind)
        }

        engine.performCardCommand(.pause, expectedPhase: .focus, expectedSession: 1)
        await controller.flush()

        let snapshot = publisher.snapshot()
        XCTAssertEqual(engine.phase, .shortBreak)
        XCTAssertEqual(engine.status, .running, "An out-of-date Focus button must not pause the current break.")
        XCTAssertEqual(snapshot.endCount, 1)
        XCTAssertEqual(snapshot.updateCount, 0)
        XCTAssertEqual(snapshot.activityIDs, Array(fixture.activityIDs.dropFirst()))
    }

    func testLaunchCreatesCurrentRunningCardAndActivationSkipsMatchingUpdate() async {
        let publisher = RecordingLiveActivityPublisher()
        let controller = LiveActivityController(publisher: publisher)
        await controller.reconcileForTesting(phase: .focus, sessionIndex: 1, status: .idle,
                                           render: .idle(phaseDurationSeconds: 120))
        XCTAssertEqual(publisher.snapshot().publications, [])

        let render = RenderState.running(phaseStart: Date(timeIntervalSinceReferenceDate: 300.25),
                                         phaseEnd: Date(timeIntervalSinceReferenceDate: 480.25))
        await controller.reconcileForTesting(phase: .longBreak, sessionIndex: 4, status: .running, render: render)
        XCTAssertEqual(publisher.snapshot().requestCount, 1)

        await controller.reconcileWhenAppBecomesActive(
            phase: .longBreak,
            sessionIndex: 4,
            sessionsPerCycle: 4,
            render: render,
            cycleRules: CycleRules(sessionsPerCycle: 4),
            upcomingBoundaries: []
        )

        XCTAssertEqual(publisher.snapshot().requestCount, 1, "Activation must update a successful launch request, not create a duplicate.")
        XCTAssertEqual(publisher.snapshot().updateCount, 0)
        XCTAssertEqual(publisher.snapshot().publications, [
            .init(action: "request", content: .init(phase: .longBreak, sessionIndex: 4, sessionsPerCycle: 4, render: render,
                                                      followUp: .complete),
                  staleDate: Date(timeIntervalSinceReferenceDate: 480.25))
        ])
    }

    func testLaunchRequestRefusalAllowsOneVisibleCardRetryOnActivation() async {
        let publisher = RecordingLiveActivityPublisher(failNextRequest: true)
        let controller = LiveActivityController(publisher: publisher)
        let render = RenderState.running(
            phaseStart: Date(timeIntervalSinceReferenceDate: 300),
            phaseEnd: Date(timeIntervalSinceReferenceDate: 420)
        )
        let rules = CycleRules(sessionsPerCycle: 4)

        await controller.reconcileForTesting(
            phase: .focus,
            sessionIndex: 1,
            sessionsPerCycle: 4,
            status: .running,
            render: render,
            cycleRules: rules
        )
        XCTAssertEqual(publisher.snapshot().requestFailureCount, 1)

        for _ in 0..<2 {
            await controller.reconcileWhenAppBecomesActive(
                phase: .focus,
                sessionIndex: 1,
                sessionsPerCycle: 4,
                render: render,
                cycleRules: rules,
                upcomingBoundaries: []
            )
        }

        XCTAssertEqual(publisher.snapshot().requestCount, 2, "A launch refusal may be retried once on activation, then the accepted card is updated.")
        XCTAssertEqual(publisher.snapshot().requestFailureCount, 1)
        XCTAssertEqual(publisher.snapshot().updateCount, 0)
    }

    func testBackgroundRefreshDuringBreakKeepsPreviouslyBookedPhaseCards() async throws {
        let fixture = try shortBreakFixture()
        let publisher = RecordingLiveActivityPublisher()
        publisher.setActivities(fixture.activities)
        let controller = LiveActivityController(publisher: publisher)

        await controller.reconcileForBackgroundRefresh(
            phase: .shortBreak,
            sessionIndex: 1,
            sessionsPerCycle: 4,
            render: fixture.currentRender,
            cycleRules: fixture.rules,
            upcomingBoundaries: fixture.upcomingBoundaries
        )

        let snapshot = publisher.snapshot()
        XCTAssertEqual(snapshot.endCount, 1)
        XCTAssertEqual(snapshot.requestCount, 0)
        XCTAssertEqual(snapshot.updateCount, 0)
        XCTAssertEqual(snapshot.activityIDs, Array(fixture.activityIDs.dropFirst()))
    }

    func testActivationDoesNotRestoreSwipedAwayPausedCardAfterSuccessfulLaunch() async {
        let publisher = RecordingLiveActivityPublisher()
        let controller = LiveActivityController(publisher: publisher)
        let paused = RenderState.paused(remainingSeconds: 75, phaseDurationSeconds: 120)
        let rules = CycleRules(sessionsPerCycle: 4)

        await controller.reconcileForTesting(
            phase: .focus,
            sessionIndex: 1,
            sessionsPerCycle: 4,
            status: .paused,
            render: paused,
            cycleRules: rules
        )
        XCTAssertEqual(publisher.snapshot().requestCount, 1)

        publisher.setActivities([])
        await controller.reconcileWhenAppBecomesActive(
            phase: .focus,
            sessionIndex: 1,
            sessionsPerCycle: 4,
            render: paused,
            cycleRules: rules,
            upcomingBoundaries: []
        )

        XCTAssertEqual(publisher.snapshot().requestCount, 1)
        XCTAssertEqual(publisher.snapshot().activityCount, 0)
    }

    func testAppRootLaunchSubmissionCreatesVisibleRunningCard() async {
        let publisher = RecordingLiveActivityPublisher()
        let controller = LiveActivityController(publisher: publisher)
        let render = RenderState.running(
            phaseStart: Date(timeIntervalSinceReferenceDate: 300),
            phaseEnd: Date(timeIntervalSinceReferenceDate: 420)
        )

        controller.submitLaunchReconciliation(
            phase: .focus,
            sessionIndex: 1,
            sessionsPerCycle: 4,
            status: .running,
            render: render,
            cycleRules: CycleRules(sessionsPerCycle: 4)
        )
        await controller.flush()

        XCTAssertEqual(publisher.snapshot().requestCount, 1)
        XCTAssertEqual(publisher.snapshot().publications.first?.content?.phase, .focus)
        XCTAssertEqual(publisher.snapshot().publications.first?.content?.render, render)
    }

    func testAppActivationBooksCurrentAndNearestSevenCards() async {
        let now = Date.now
        let rules = CycleRules(sessionsPerCycle: 12, autoStartBreaks: true, autoStartFocus: true)
        let schedule = PhaseSchedule(
            startingPhase: .focus,
            sessionIndex: 1,
            firstPhaseEnd: now.addingTimeInterval(120),
            rules: rules,
            durations: PhaseDurations(focusSeconds: 120, shortBreakSeconds: 60, longBreakSeconds: 180)
        )
        let publisher = RecordingLiveActivityPublisher()
        let controller = LiveActivityController(publisher: publisher)
        let runningRender = RenderState.running(phaseStart: now, phaseEnd: now.addingTimeInterval(120))

        await controller.reconcileForTesting(
            phase: .focus,
            sessionIndex: 1,
            sessionsPerCycle: 12,
            status: .running,
            render: runningRender,
            cycleRules: rules,
            upcomingBoundaries: schedule.boundaries
        )

        await controller.reconcileWhenAppBecomesActive(
            phase: .focus,
            sessionIndex: 1,
            sessionsPerCycle: 12,
            render: runningRender,
            cycleRules: rules,
            upcomingBoundaries: schedule.boundaries
        )

        XCTAssertEqual(publisher.snapshot().requestCount, 8)
        XCTAssertEqual(publisher.snapshot().publications.count, 8, "Launch requests the visible card and activation books seven future cards without refreshing the visible card.")
        XCTAssertEqual(publisher.snapshot().publications.first?.content?.phase, .focus)
        XCTAssertEqual(
            publisher.snapshot().publications.first?.content?.followUp,
            .phase(
                phase: .shortBreak,
                sessionIndex: 1,
                phaseStart: schedule.boundaries[0].phaseEnd,
                phaseEnd: schedule.boundaries[1].phaseEnd
            )
        )
        XCTAssertEqual(
            publisher.snapshot().publications.dropFirst().compactMap { $0.content?.phase },
            stride(from: 2, to: 16, by: 2).map { schedule.boundaries[$0] }
                .map(\.phase)
        )
    }

    func testNonCapacityBookingRefusalLeavesCardsAndMakesPreviousCardCarryNextPhase() async throws {
        let now = Date.now
        let rules = CycleRules(sessionsPerCycle: 4, autoStartBreaks: true, autoStartFocus: true)
        let schedule = PhaseSchedule(
            startingPhase: .focus,
            sessionIndex: 1,
            firstPhaseEnd: now.addingTimeInterval(120),
            rules: rules,
            durations: PhaseDurations(focusSeconds: 120, shortBreakSeconds: 60, longBreakSeconds: 180)
        )
        let currentRender = RenderState.running(phaseStart: now, phaseEnd: now.addingTimeInterval(120))
        let currentCard = try XCTUnwrap(LiveActivityPlanner.plan(
            phase: .focus,
            sessionIndex: 1,
            sessionsPerCycle: 4,
            render: currentRender,
            cycleRules: rules,
            upcomingBoundaries: schedule.boundaries,
            activities: [],
            now: now
        ).currentCard)
        let publisher = RecordingLiveActivityPublisher(refusingRequestNumbers: [1])
        publisher.setActivities([
            LiveActivityActivitySnapshot(id: "visible", lifecycle: .active, card: currentCard)
        ])
        let controller = LiveActivityController(publisher: publisher)

        await controller.reconcileWhenAppBecomesActive(
            phase: .focus,
            sessionIndex: 1,
            sessionsPerCycle: 4,
            render: currentRender,
            cycleRules: rules,
            upcomingBoundaries: schedule.boundaries
        )

        let snapshot = publisher.snapshot()
        XCTAssertEqual(snapshot.requestFailureCount, 1)
        XCTAssertEqual(snapshot.requestCount, 1, "A non-capacity refusal must not retry.")
        XCTAssertEqual(snapshot.endCount, 0, "A non-capacity refusal must not cancel an existing card.")
        XCTAssertEqual(snapshot.activityIDs, ["visible"])
        XCTAssertEqual(snapshot.publications.last?.action, "update")
        XCTAssertEqual(snapshot.publications.last?.content?.followUp, .phase(
            phase: .shortBreak,
            sessionIndex: 1,
            phaseStart: schedule.boundaries[0].phaseEnd,
            phaseEnd: schedule.boundaries[1].phaseEnd
        ))
    }

    func testBackgroundReconciliationKeepsAnUnbookedFollowUpOnALegacyCard() async throws {
        let start = Date.now
        let rules = CycleRules(sessionsPerCycle: 4, autoStartBreaks: true, autoStartFocus: true)
        let schedule = PhaseSchedule(
            startingPhase: .shortBreak,
            sessionIndex: 1,
            firstPhaseEnd: start.addingTimeInterval(60),
            rules: rules,
            durations: PhaseDurations(focusSeconds: 120, shortBreakSeconds: 60, longBreakSeconds: 180)
        )
        let currentRender = RenderState.running(phaseStart: start, phaseEnd: schedule.boundaries[0].phaseEnd)
        let plannedCurrentCard = try XCTUnwrap(LiveActivityPlanner.plan(
            phase: .shortBreak,
            sessionIndex: 1,
            sessionsPerCycle: 4,
            render: currentRender,
            cycleRules: rules,
            upcomingBoundaries: schedule.boundaries,
            activities: [],
            now: start
        ).currentCard)
        let legacyPairedCard = LiveActivityCardPlan(
            phase: .focus,
            sessionIndex: 2,
            sessionsPerCycle: 4,
            render: .running(
                phaseStart: schedule.boundaries[0].phaseEnd,
                phaseEnd: schedule.boundaries[1].phaseEnd
            ),
            followUp: .complete,
            relevanceDate: schedule.boundaries[0].phaseEnd
        )
        let publisher = RecordingLiveActivityPublisher()
        publisher.setActivities([
            .init(id: "visible-break", lifecycle: .active, card: plannedCurrentCard),
            .init(id: "legacy-booking", lifecycle: .pending, card: legacyPairedCard)
        ])
        let controller = LiveActivityController(publisher: publisher)

        await controller.reconcileForBackgroundRefresh(
            phase: .shortBreak,
            sessionIndex: 1,
            sessionsPerCycle: 4,
            render: currentRender,
            cycleRules: rules,
            upcomingBoundaries: schedule.boundaries
        )

        let snapshot = publisher.snapshot()
        XCTAssertEqual(snapshot.endCount, 0)
        XCTAssertEqual(snapshot.requestCount, 0)
        XCTAssertEqual(snapshot.updateCount, 1)
        XCTAssertEqual(snapshot.activityIDs, ["visible-break", "legacy-booking"])
        XCTAssertEqual(
            snapshot.publications.first?.content?.followUp,
            .phase(
                phase: .shortBreak,
                sessionIndex: 2,
                phaseStart: schedule.boundaries[1].phaseEnd,
                phaseEnd: schedule.boundaries[2].phaseEnd
            )
        )
        XCTAssertEqual(
            snapshot.activities.first(where: { $0.id == "legacy-booking" })?.card.followUp,
            .phase(
                phase: .shortBreak,
                sessionIndex: 2,
                phaseStart: schedule.boundaries[1].phaseEnd,
                phaseEnd: schedule.boundaries[2].phaseEnd
            ),
            "A card may show Complete only when the following phase has its own activity."
        )
    }

    func testCapacityFallbackUpdatesPendingCardWithAlertAndKeepsItsSchedule() async {
        let now = Date.now
        let rules = CycleRules(sessionsPerCycle: 4, autoStartBreaks: true, autoStartFocus: true)
        let schedule = PhaseSchedule(
            startingPhase: .focus,
            sessionIndex: 1,
            firstPhaseEnd: now.addingTimeInterval(120),
            rules: rules,
            durations: PhaseDurations(focusSeconds: 120, shortBreakSeconds: 60, longBreakSeconds: 180)
        )
        let publisher = RecordingLiveActivityPublisher(capacityRefusingRequestNumbers: [6])
        let controller = LiveActivityController(publisher: publisher)
        let render = RenderState.running(phaseStart: now, phaseEnd: now.addingTimeInterval(120))

        await controller.reconcileForTesting(
            phase: .focus,
            sessionIndex: 1,
            sessionsPerCycle: 4,
            status: .running,
            render: render,
            cycleRules: rules,
            upcomingBoundaries: schedule.boundaries
        )
        await controller.reconcileWhenAppBecomesActive(
            phase: .focus,
            sessionIndex: 1,
            sessionsPerCycle: 4,
            render: render,
            cycleRules: rules,
            upcomingBoundaries: schedule.boundaries
        )

        let snapshot = publisher.snapshot()
        XCTAssertEqual(snapshot.requestCount, 7, "Rebuilding paired coverage cancels an obsolete pending card, then books its replacement.")
        XCTAssertEqual(snapshot.requestFailureCount, 1)
        XCTAssertEqual(snapshot.activityCount, 5)
        XCTAssertEqual(snapshot.endCount, 1, "Replanning cancels only the obsolete pending card.")
        XCTAssertEqual(snapshot.pendingUpdateRejectionCount, 0, "Pending updates need the booking alert configuration.")
        XCTAssertEqual(snapshot.updateCount, 3)
        XCTAssertEqual(snapshot.updatedPendingAlertPhases, [.shortBreak, .shortBreak])
        let updatedActivity = snapshot.activities.first(where: {
            $0.card.phase == .focus && $0.card.sessionIndex == 3
        })
        XCTAssertEqual(updatedActivity?.lifecycle, .pending)
        XCTAssertEqual(updatedActivity?.card.relevanceDate, schedule.boundaries[3].phaseEnd)
        XCTAssertEqual(updatedActivity?.card.followUp, .phase(
            phase: .shortBreak,
            sessionIndex: 3,
            phaseStart: schedule.boundaries[4].phaseEnd,
            phaseEnd: schedule.boundaries[5].phaseEnd
        ))

        let cardsByOccurrence = Dictionary(uniqueKeysWithValues: snapshot.activities.map { activity in
            (PhaseOccurrence(phase: activity.card.phase, sessionIndex: activity.card.sessionIndex), activity.card.followUp)
        })
        XCTAssertEqual(cardsByOccurrence[PhaseOccurrence(phase: .focus, sessionIndex: 1)], .complete)
        XCTAssertEqual(cardsByOccurrence[PhaseOccurrence(phase: .shortBreak, sessionIndex: 1)], .complete)
        XCTAssertEqual(cardsByOccurrence[PhaseOccurrence(phase: .focus, sessionIndex: 2)], .phase(
            phase: .shortBreak,
            sessionIndex: 2,
            phaseStart: schedule.boundaries[2].phaseEnd,
            phaseEnd: schedule.boundaries[3].phaseEnd
        ))
        XCTAssertEqual(cardsByOccurrence[PhaseOccurrence(phase: .focus, sessionIndex: 3)], .phase(
            phase: .shortBreak,
            sessionIndex: 3,
            phaseStart: schedule.boundaries[4].phaseEnd,
            phaseEnd: schedule.boundaries[5].phaseEnd
        ))
        XCTAssertEqual(cardsByOccurrence[PhaseOccurrence(phase: .focus, sessionIndex: 4)], .phase(
            phase: .longBreak,
            sessionIndex: 4,
            phaseStart: schedule.boundaries[6].phaseEnd,
            phaseEnd: schedule.boundaries[7].phaseEnd
        ))
    }

    func testPublisherRejectsPendingUpdateWithoutAlertConfiguration() async throws {
        let start = Date.now.addingTimeInterval(60)
        let card = LiveActivityCardPlan(
            phase: .focus,
            sessionIndex: 1,
            sessionsPerCycle: 4,
            render: .running(phaseStart: start, phaseEnd: start.addingTimeInterval(1_500)),
            followUp: .complete,
            relevanceDate: start,
            alertPhase: .shortBreak
        )
        let publisher = RecordingLiveActivityPublisher()
        let activityID = try publisher.request(card)

        let waitingCard = LiveActivityCardPlan(
            phase: card.phase,
            sessionIndex: card.sessionIndex,
            sessionsPerCycle: card.sessionsPerCycle,
            render: card.render,
            followUp: .waiting,
            relevanceDate: card.relevanceDate,
            alertPhase: card.alertPhase
        )
        let rejectedUpdate = await publisher.update(
            activityID: activityID,
            card: waitingCard,
            alertPhase: nil
        )

        XCTAssertFalse(rejectedUpdate)
        let snapshot = publisher.snapshot()
        XCTAssertEqual(snapshot.pendingUpdateRejectionCount, 1)
        XCTAssertEqual(snapshot.activities.first?.lifecycle, .pending)
        XCTAssertEqual(snapshot.activities.first?.card, card)
    }

    func testPendingFallbackCardCarriesRefusedPhaseWithItsBookingAlert() async throws {
        let now = Date.now
        let rules = CycleRules(sessionsPerCycle: 4, autoStartBreaks: true, autoStartFocus: true)
        let schedule = PhaseSchedule(
            startingPhase: .focus,
            sessionIndex: 1,
            firstPhaseEnd: now.addingTimeInterval(120),
            rules: rules,
            durations: PhaseDurations(focusSeconds: 120, shortBreakSeconds: 60, longBreakSeconds: 180)
        )
        let currentRender = RenderState.running(phaseStart: now, phaseEnd: now.addingTimeInterval(120))
        let currentCard = try XCTUnwrap(LiveActivityPlanner.plan(
            phase: .focus,
            sessionIndex: 1,
            sessionsPerCycle: 4,
            render: currentRender,
            cycleRules: rules,
            upcomingBoundaries: schedule.boundaries,
            activities: [],
            now: now
        ).currentCard)
        let pendingShortBreak = LiveActivityCardPlan(
            phase: .shortBreak,
            sessionIndex: 1,
            sessionsPerCycle: 4,
            render: .running(
                phaseStart: schedule.boundaries[0].phaseEnd,
                phaseEnd: schedule.boundaries[1].phaseEnd
            ),
            followUp: .complete,
            relevanceDate: schedule.boundaries[0].phaseEnd,
            alertPhase: .focus
        )
        let publisher = RecordingLiveActivityPublisher(refusingRequestNumbers: [1])
        publisher.setActivities([
            .init(id: "visible", lifecycle: .active, card: currentCard),
            .init(id: "pending-short-break", lifecycle: .pending, card: pendingShortBreak)
        ])
        let controller = LiveActivityController(publisher: publisher)

        await controller.reconcileWhenAppBecomesActive(
            phase: .focus,
            sessionIndex: 1,
            sessionsPerCycle: 4,
            render: currentRender,
            cycleRules: rules,
            upcomingBoundaries: schedule.boundaries
        )

        let snapshot = publisher.snapshot()
        XCTAssertEqual(snapshot.requestFailureCount, 1)
        XCTAssertEqual(snapshot.pendingUpdateRejectionCount, 0)
        XCTAssertEqual(snapshot.updatedPendingAlertPhases, [.focus])
        XCTAssertEqual(snapshot.endCount, 0)
        XCTAssertEqual(snapshot.activities.first(where: { $0.id == "pending-short-break" })?.lifecycle, .pending)
        XCTAssertEqual(snapshot.activities.first(where: { $0.id == "pending-short-break" })?.card.followUp, .phase(
            phase: .focus,
            sessionIndex: 2,
            phaseStart: schedule.boundaries[1].phaseEnd,
            phaseEnd: schedule.boundaries[2].phaseEnd
        ))
    }

    func testPendingCurrentCardIsCancelledBeforeVisibleFallbackIsUpdated() async throws {
        let now = Date.now
        let rules = CycleRules(sessionsPerCycle: 4, autoStartBreaks: true, autoStartFocus: true)
        let schedule = PhaseSchedule(
            startingPhase: .focus,
            sessionIndex: 2,
            firstPhaseEnd: now.addingTimeInterval(120),
            rules: rules,
            durations: PhaseDurations(focusSeconds: 120, shortBreakSeconds: 60, longBreakSeconds: 180)
        )
        let currentRender = RenderState.running(phaseStart: now, phaseEnd: now.addingTimeInterval(120))
        let currentPlan = LiveActivityPlanner.plan(
            phase: .focus,
            sessionIndex: 2,
            sessionsPerCycle: 4,
            render: currentRender,
            cycleRules: rules,
            upcomingBoundaries: schedule.boundaries,
            activities: [],
            now: now
        )
        let currentCard = try XCTUnwrap(currentPlan.currentCard)
        let priorStart = now.addingTimeInterval(-120)
        let previousCard = LiveActivityCardPlan(
            phase: .focus,
            sessionIndex: 1,
            sessionsPerCycle: 4,
            render: .running(phaseStart: priorStart, phaseEnd: now),
            followUp: .waiting,
            relevanceDate: priorStart
        )
        let publisher = RecordingLiveActivityPublisher()
        publisher.setActivities([
            .init(id: "old-visible", lifecycle: .active, card: previousCard),
            .init(id: "late-current", lifecycle: .pending, card: currentCard)
        ])
        let cancellationWaiter = RecordingLiveActivityCancellationWaiter()
        let controller = LiveActivityController(publisher: publisher, cancellationWaiter: cancellationWaiter)

        await controller.reconcileWhenAppBecomesActive(
            phase: .focus,
            sessionIndex: 2,
            sessionsPerCycle: 4,
            render: currentRender,
            cycleRules: rules,
            upcomingBoundaries: schedule.boundaries
        )

        XCTAssertEqual(publisher.snapshot().actions, ["end", "update", "request", "request", "request", "request", "request"])
        XCTAssertEqual(publisher.snapshot().publications[0].action, "end")
        XCTAssertEqual(publisher.snapshot().publications[1].content?.sessionIndex, 2)
        XCTAssertEqual(cancellationWaiter.waitCount, 20)
        XCTAssertEqual(publisher.snapshot().activityIDs.count, 6)
    }

    func testVisibleActivityUpdatesBeforeUnrelatedBookedCardsAreCancelled() async throws {
        let now = Date.now
        let rules = CycleRules(sessionsPerCycle: 4)
        let schedule = PhaseSchedule(
            startingPhase: .focus,
            sessionIndex: 2,
            firstPhaseEnd: now.addingTimeInterval(120),
            rules: rules,
            durations: PhaseDurations(focusSeconds: 120, shortBreakSeconds: 60, longBreakSeconds: 180)
        )
        let currentRender = RenderState.running(phaseStart: now, phaseEnd: now.addingTimeInterval(120))
        let priorStart = now.addingTimeInterval(-120)
        let previousCard = LiveActivityCardPlan(
            phase: .focus,
            sessionIndex: 1,
            sessionsPerCycle: 4,
            render: .running(phaseStart: priorStart, phaseEnd: now),
            followUp: .waiting,
            relevanceDate: priorStart
        )
        let publisher = RecordingLiveActivityPublisher()
        publisher.setActivities([
            .init(id: "visible-card", lifecycle: .active, card: previousCard),
            .init(id: "obsolete-booking", lifecycle: .pending, card: previousCard)
        ])
        let controller = LiveActivityController(publisher: publisher)

        await controller.reconcileWhenAppBecomesActive(
            phase: .focus,
            sessionIndex: 2,
            sessionsPerCycle: 4,
            render: currentRender,
            cycleRules: rules,
            upcomingBoundaries: schedule.boundaries
        )

        XCTAssertEqual(publisher.snapshot().actions.prefix(2), ["update", "end"])
        XCTAssertEqual(publisher.snapshot().publications.first?.content?.sessionIndex, 2)
        XCTAssertFalse(publisher.snapshot().activityIDs.contains("obsolete-booking"))
    }

    func testPendingCurrentCardBecomesActiveBeforePreviousCardEnds() async throws {
        let now = Date.now
        let rules = CycleRules(sessionsPerCycle: 4, autoStartBreaks: true, autoStartFocus: true)
        let schedule = PhaseSchedule(
            startingPhase: .focus,
            sessionIndex: 2,
            firstPhaseEnd: now.addingTimeInterval(120),
            rules: rules,
            durations: PhaseDurations(focusSeconds: 120, shortBreakSeconds: 60, longBreakSeconds: 180)
        )
        let currentRender = RenderState.running(phaseStart: now, phaseEnd: now.addingTimeInterval(120))
        let currentCard = try XCTUnwrap(LiveActivityPlanner.plan(
            phase: .focus,
            sessionIndex: 2,
            sessionsPerCycle: 4,
            render: currentRender,
            cycleRules: rules,
            upcomingBoundaries: schedule.boundaries,
            activities: [],
            now: now
        ).currentCard)
        let priorStart = now.addingTimeInterval(-120)
        let previousCard = LiveActivityCardPlan(
            phase: .focus,
            sessionIndex: 1,
            sessionsPerCycle: 4,
            render: .running(phaseStart: priorStart, phaseEnd: now),
            followUp: .waiting,
            relevanceDate: priorStart
        )
        let publisher = RecordingLiveActivityPublisher()
        publisher.setActivities([
            .init(id: "old-visible", lifecycle: .active, card: previousCard),
            .init(id: "starting-current", lifecycle: .pending, card: currentCard)
        ])
        let cancellationWaiter = RecordingLiveActivityCancellationWaiter {
            publisher.setActivityLifecycle("starting-current", lifecycle: .active)
        }
        let controller = LiveActivityController(publisher: publisher, cancellationWaiter: cancellationWaiter)

        await controller.reconcileWhenAppBecomesActive(
            phase: .focus,
            sessionIndex: 2,
            sessionsPerCycle: 4,
            render: currentRender,
            cycleRules: rules,
            upcomingBoundaries: schedule.boundaries
        )

        XCTAssertEqual(publisher.snapshot().actions.prefix(2), ["end", "request"])
        XCTAssertEqual(publisher.snapshot().publications[0].content?.sessionIndex, 1)
        XCTAssertEqual(publisher.snapshot().publications[1].content?.sessionIndex, 2)
        XCTAssertEqual(cancellationWaiter.waitCount, 1)
        XCTAssertEqual(publisher.snapshot().activityIDs.first, "starting-current")
    }

    private func shortBreakFixture() throws -> ShortBreakFixture {
        let breakStart = Date(timeIntervalSinceReferenceDate: 1_000)
        let rules = CycleRules(sessionsPerCycle: 4)
        let durations = PhaseDurations(focusSeconds: 120, shortBreakSeconds: 60, longBreakSeconds: 180)
        let focusSchedule = PhaseSchedule(
            startingPhase: .focus,
            sessionIndex: 1,
            firstPhaseEnd: breakStart,
            rules: rules,
            durations: durations
        )
        let focusPlan = LiveActivityPlanner.plan(
            phase: .focus,
            sessionIndex: 1,
            sessionsPerCycle: 4,
            render: .running(phaseStart: breakStart.addingTimeInterval(-120), phaseEnd: breakStart),
            cycleRules: rules,
            upcomingBoundaries: focusSchedule.boundaries,
            activities: [],
            now: breakStart.addingTimeInterval(-120)
        )
        let visibleFocus = try XCTUnwrap(focusPlan.currentCard)
        let bookedCards = focusPlan.futureCardsToBook.enumerated().map { index, card in
            LiveActivityActivitySnapshot(
                id: "booked-\(index)",
                lifecycle: index == 0 ? .active : .pending,
                card: card
            )
        }
        let activities = [
            LiveActivityActivitySnapshot(id: "visible-focus", lifecycle: .stale, card: visibleFocus)
        ] + bookedCards
        let breakEnd = breakStart.addingTimeInterval(60)
        let breakSchedule = PhaseSchedule(
            startingPhase: .shortBreak,
            sessionIndex: 1,
            firstPhaseEnd: breakEnd,
            rules: rules,
            durations: durations
        )

        return ShortBreakFixture(
            breakStart: breakStart,
            breakEnd: breakEnd,
            rules: rules,
            currentRender: .running(phaseStart: breakStart, phaseEnd: breakEnd),
            upcomingBoundaries: breakSchedule.boundaries,
            activities: activities
        )
    }

    private struct ShortBreakFixture {
        let breakStart: Date
        let breakEnd: Date
        let rules: CycleRules
        let currentRender: RenderState
        let upcomingBoundaries: [PhaseBoundary]
        let activities: [LiveActivityActivitySnapshot]

        var activityIDs: [String] { activities.map(\.id) }
    }

    private struct ShortBreakTestDurations: DurationProviding {
        let cycleRules = CycleRules(sessionsPerCycle: 4)

        func duration(for phase: Phase) -> Int {
            switch phase {
            case .focus: 120
            case .shortBreak: 60
            case .longBreak: 180
            }
        }
    }
}

private extension LiveActivityController {
    nonisolated func submit(
        phase: Phase,
        sessionIndex: Int,
        sessionsPerCycle: Int,
        render: RenderState,
        kind: TimerEngine.TransitionKind,
        continuesAutomatically: Bool,
        cycleRules: CycleRules? = nil,
        upcomingBoundaries: [PhaseBoundary] = []
    ) {
        let rules = cycleRules ?? CycleRules(
            sessionsPerCycle: sessionsPerCycle,
            autoStartBreaks: continuesAutomatically,
            autoStartFocus: continuesAutomatically
        )
        submit(
            state: TimerSyncState(
                phase: phase,
                sessionIndex: sessionIndex,
                render: render,
                cycleRules: rules,
                upcomingBoundaries: upcomingBoundaries
            ),
            kind: kind
        )
    }

    nonisolated func submitLaunchReconciliation(
        phase: Phase,
        sessionIndex: Int,
        sessionsPerCycle: Int,
        status: RunStatus,
        render: RenderState,
        cycleRules: CycleRules? = nil,
        upcomingBoundaries: [PhaseBoundary] = []
    ) {
        let rules = cycleRules ?? CycleRules(sessionsPerCycle: sessionsPerCycle)
        submitLaunchReconciliation(state: TimerSyncState(
            phase: phase,
            sessionIndex: sessionIndex,
            render: render,
            cycleRules: rules,
            upcomingBoundaries: upcomingBoundaries
        ))
    }

    func reconcileForBackgroundRefresh(
        phase: Phase,
        sessionIndex: Int,
        sessionsPerCycle: Int,
        render: RenderState,
        cycleRules: CycleRules,
        upcomingBoundaries: [PhaseBoundary]
    ) async {
        await reconcileForBackgroundRefresh(state: TimerSyncState(
            phase: phase,
            sessionIndex: sessionIndex,
            render: render,
            cycleRules: cycleRules,
            upcomingBoundaries: upcomingBoundaries
        ))
    }

    func reconcileWhenAppBecomesActive(
        phase: Phase,
        sessionIndex: Int,
        sessionsPerCycle: Int,
        render: RenderState,
        cycleRules: CycleRules,
        upcomingBoundaries: [PhaseBoundary]
    ) async {
        await reconcileWhenAppBecomesActive(state: TimerSyncState(
            phase: phase,
            sessionIndex: sessionIndex,
            render: render,
            cycleRules: cycleRules,
            upcomingBoundaries: upcomingBoundaries
        ))
    }

    nonisolated func submit(
        phase: Phase,
        sessionIndex: Int,
        render: RenderState,
        kind: TimerEngine.TransitionKind,
        continuesAutomatically: Bool = true
    ) {
        submit(phase: phase, sessionIndex: sessionIndex,
               sessionsPerCycle: TimerSettings.classicSessionsPerCycle, render: render,
               kind: kind, continuesAutomatically: continuesAutomatically)
    }

    func reconcileForTesting(
        phase: Phase,
        sessionIndex: Int,
        sessionsPerCycle: Int = TimerSettings.classicSessionsPerCycle,
        status: RunStatus,
        render: RenderState,
        cycleRules: CycleRules? = nil,
        upcomingBoundaries: [PhaseBoundary] = []
    ) async {
        submitLaunchReconciliation(
            phase: phase,
            sessionIndex: sessionIndex,
            sessionsPerCycle: sessionsPerCycle,
            status: status,
            render: render,
            cycleRules: cycleRules,
            upcomingBoundaries: upcomingBoundaries
        )
        await flush()
    }
}

#endif

@MainActor
final class PhaseCompletionControllerTests: XCTestCase {
    func testFlushWaitsUntilPreviouslySubmittedNotificationScheduleFinishes() async {
        let notifier = RecordingPhaseCompletionNotifier()
        notifier.suspendNextSchedule()
        let controller = PhaseCompletionController(notifier: notifier)
        let deadline = Date(timeIntervalSinceReferenceDate: 220)
        controller.submit(
            phase: .focus,
            sessionIndex: 1,
            sessionsPerCycle: 4,
            render: .running(
                phaseStart: Date(timeIntervalSinceReferenceDate: 100),
                phaseEnd: deadline
            ),
            kind: .started,
            continuesAutomatically: true,
            upcomingBoundaries: [PhaseBoundary(phase: .focus, sessionIndex: 1, phaseEnd: deadline)]
        )
        await waitForSuspendedFakeOperation { notifier.snapshot().scheduleSuspended }

        var flushCompleted = false
        let flushTask = Task {
            await controller.flush()
            flushCompleted = true
        }
        await Task.yield()
        XCTAssertFalse(flushCompleted)

        notifier.resumeSuspendedSchedule()
        await flushTask.value
        XCTAssertTrue(flushCompleted)
        XCTAssertEqual(notifier.snapshot().scheduledDeadlines, [deadline])
    }

    func testRestartCycleCancelsPendingCompletionNotifications() async {
        let notifier = RecordingPhaseCompletionNotifier()
        let controller = PhaseCompletionController(notifier: notifier)
        let initialState = TimerSnapshot(
            phase: .longBreak,
            status: .idle,
            sessionIndex: 4,
            endDate: nil,
            pausedRemaining: nil
        )
        let engine = TimerEngine(
            durationProvider: TestDurationProvider(durations: .classic),
            dateProvider: TestDateProvider(),
            persister: TestTimerStateStore(snapshot: initialState),
            onStateChange: { state, kind in
                controller.submit(state: state, kind: kind)
            }
        )

        engine.start()
        await controller.flush()
        engine.restartCycle()
        await controller.flush()

        XCTAssertEqual(engine.phase, .focus)
        XCTAssertEqual(engine.sessionIndex, 1)
        XCTAssertEqual(notifier.snapshot().actions, [
            .schedule(phase: .longBreak, deadline: Date(timeIntervalSinceReferenceDate: 1_000)),
            .cancel
        ])
    }

    func testInterleavedTransitionsPreserveOrderAndIgnoreNonRunningStarts() async {
        let notifier = RecordingPhaseCompletionNotifier()
        let controller = PhaseCompletionController(notifier: notifier)
        let deadline = Date(timeIntervalSinceReferenceDate: 220)
        let running = RenderState.running(phaseStart: Date(timeIntervalSinceReferenceDate: 100), phaseEnd: deadline)
        let paused = RenderState.paused(remainingSeconds: 50, phaseDurationSeconds: 120)
        let idle = RenderState.idle(phaseDurationSeconds: 120)
        let transitions: [(TimerEngine.TransitionKind, RenderState)] = [
            (.started, running), (.paused, paused), (.resumed, running),
            (.reset, idle), (.startedNext, running), (.skipped, idle), (.completed, .complete),
            (.reconciled, running), (.reconciled, .complete)
        ]
        for (kind, render) in transitions {
            controller.submit(phase: .focus, sessionIndex: 1, render: render, kind: kind)
        }

        for kind: TimerEngine.TransitionKind in [.started, .resumed, .startedNext] {
            for render in [idle, paused, .complete] {
                controller.submit(phase: .focus, sessionIndex: 1, render: render, kind: kind)
            }
        }
        // A distinct trailing schedule proves all preceding no-op events were consumed.
        let finalDeadline = Date(timeIntervalSinceReferenceDate: 400)
        controller.submit(phase: .shortBreak, sessionIndex: 2,
                          render: .running(phaseStart: deadline, phaseEnd: finalDeadline), kind: .startedNext)
        await controller.flush()
        XCTAssertEqual(notifier.snapshot().actions, [
            .schedule(phase: .focus, deadline: deadline), .cancel,
            .schedule(phase: .focus, deadline: deadline), .cancel,
            .schedule(phase: .focus, deadline: deadline), .cancel,
            .schedule(phase: .focus, deadline: deadline), .cancel,
            .schedule(phase: .shortBreak, deadline: finalDeadline)
        ])
    }

    func testEveryTransitionKindMapsToTheNotificationDecisionTable() async {
        let notifier = RecordingPhaseCompletionNotifier()
        let controller = PhaseCompletionController(notifier: notifier)
        let running = RenderState.running(
            phaseStart: Date(timeIntervalSinceReferenceDate: 100),
            phaseEnd: Date(timeIntervalSinceReferenceDate: 220)
        )
        let staticRender = RenderState.paused(remainingSeconds: 50, phaseDurationSeconds: 120)
        let resumed = RenderState.running(phaseStart: Date(timeIntervalSinceReferenceDate: 160),
                                          phaseEnd: Date(timeIntervalSinceReferenceDate: 280))

        controller.submit(phase: .focus, sessionIndex: 1, render: running, kind: .started)
        controller.submit(phase: .focus, sessionIndex: 1, render: resumed, kind: .resumed)
        controller.submit(phase: .focus, sessionIndex: 1, render: running, kind: .reanchored)
        controller.submit(phase: .shortBreak, sessionIndex: 1, render: running, kind: .startedNext)
        controller.submit(phase: .focus, sessionIndex: 1, render: resumed, kind: .reconciled)
        await controller.flush()
        XCTAssertEqual(notifier.snapshot().scheduledPhases, [.focus, .focus, .focus, .shortBreak, .focus])
        XCTAssertEqual(notifier.snapshot().scheduledDeadlines, [220, 280, 220, 220, 280].map {
            Date(timeIntervalSinceReferenceDate: $0)
        })

        controller.submit(phase: .focus, sessionIndex: 1, render: staticRender, kind: .paused)
        controller.submit(phase: .focus, sessionIndex: 1, render: staticRender, kind: .reanchored)
        controller.submit(phase: .focus, sessionIndex: 1, render: staticRender, kind: .reset)
        controller.submit(phase: .shortBreak, sessionIndex: 1, render: .idle(phaseDurationSeconds: 60), kind: .skipped)
        controller.submit(phase: .shortBreak, sessionIndex: 1, render: .complete, kind: .completed, continuesAutomatically: false)
        await controller.flush()
        XCTAssertEqual(notifier.snapshot().cancelCount, 5)
    }

    func testLiveAndCatchUpPassEveryNotificationChoiceCombinationToBookedChains() async {
        let rules = CycleRules(sessionsPerCycle: 4)
        let boundaries = [
            PhaseBoundary(phase: .focus, sessionIndex: 1, phaseEnd: Date(timeIntervalSinceReferenceDate: 220)),
            PhaseBoundary(phase: .shortBreak, sessionIndex: 1, phaseEnd: Date(timeIntervalSinceReferenceDate: 280)),
            PhaseBoundary(phase: .longBreak, sessionIndex: 4, phaseEnd: Date(timeIntervalSinceReferenceDate: 340))
        ]
        let kinds: [PhaseNotificationKind] = [.focus, .breakCompletion, .cycle]
        let running = RenderState.running(
            phaseStart: Date(timeIntervalSinceReferenceDate: 100),
            phaseEnd: Date(timeIntervalSinceReferenceDate: 220)
        )

        for kind: TimerEngine.TransitionKind in [.started, .reconciled] {
            for mask in 0..<8 {
                var choices = PhaseNotificationChoices()
                for (index, category) in kinds.enumerated() {
                    choices.setEnabled(mask & (1 << index) != 0, for: category)
                }
                let notifier = RecordingPhaseCompletionNotifier()
                let controller = PhaseCompletionController(notifier: notifier)
                controller.submit(
                    phase: .focus,
                    sessionIndex: 1,
                    sessionsPerCycle: 4,
                    render: running,
                    kind: kind,
                    continuesAutomatically: true,
                    upcomingBoundaries: boundaries,
                    cycleRules: rules,
                    notificationChoices: choices
                )
                await controller.flush()

                let chains = notifier.snapshot().scheduledChains
                XCTAssertEqual(chains.count, 1, "kind=\(kind), mask=\(mask)")
                XCTAssertEqual(chains[0].0, boundaries, "kind=\(kind), mask=\(mask)")
                XCTAssertEqual(chains[0].1, rules, "kind=\(kind), mask=\(mask)")
                XCTAssertEqual(chains[0].2, choices, "kind=\(kind), mask=\(mask)")
            }
        }
    }

    func testChangingNotificationChoicesReplacesTheExistingBookedChain() async {
        let notifier = RecordingPhaseCompletionNotifier()
        let controller = PhaseCompletionController(notifier: notifier)
        let boundaries = [PhaseBoundary(
            phase: .focus,
            sessionIndex: 1,
            phaseEnd: Date(timeIntervalSinceReferenceDate: 220)
        )]
        controller.submit(
            phase: .focus,
            sessionIndex: 1,
            sessionsPerCycle: 4,
            render: .running(
                phaseStart: Date(timeIntervalSinceReferenceDate: 100),
                phaseEnd: Date(timeIntervalSinceReferenceDate: 220)
            ),
            kind: .started,
            continuesAutomatically: true,
            upcomingBoundaries: boundaries
        )
        await controller.flush()
        var choices = PhaseNotificationChoices()
        choices.focus = false
        controller.updateNotificationChoices(choices)
        await controller.flush()

        let chains = notifier.snapshot().scheduledChains
        XCTAssertEqual(chains.count, 2)
        XCTAssertEqual(chains[0].0, boundaries)
        XCTAssertEqual(chains[1].0, boundaries)
        XCTAssertTrue(chains[0].2.focus)
        XCTAssertFalse(chains[1].2.focus)
        XCTAssertEqual(notifier.snapshot().cancelCount, 0)
    }

    func testCardPauseCancelsBookedNotificationsAndResumeBooksThemAgain() async {
        let notifier = RecordingPhaseCompletionNotifier()
        let controller = PhaseCompletionController(notifier: notifier)
        let clock = TestDateProvider()
        let engine = TimerEngine(
            durationProvider: TestDurationProvider(durations: .classic),
            dateProvider: clock,
            persister: TestTimerStateStore()
        )
        engine.onStateChange = { state, kind in
            controller.submit(state: state, kind: kind)
        }

        engine.start()
        await controller.flush()
        let originallyBookedCount = notifier.snapshot().scheduleCount

        engine.performCardCommand(.pause, expectedPhase: .focus, expectedSession: 1)
        await controller.flush()

        XCTAssertEqual(engine.status, .paused)
        XCTAssertEqual(notifier.snapshot().scheduleCount, originallyBookedCount)
        XCTAssertEqual(notifier.snapshot().actions.last, .cancel)

        engine.performCardCommand(.resume, expectedPhase: .focus, expectedSession: 1)
        await controller.flush()

        XCTAssertEqual(engine.status, .running)
        XCTAssertEqual(notifier.snapshot().cancelCount, 1)
        XCTAssertEqual(notifier.snapshot().scheduledDeadlines.last, engine.upcomingBoundaries.last?.phaseEnd)
    }

}

private extension PhaseCompletionController {
    nonisolated func submit(
        phase: Phase,
        sessionIndex: Int,
        render: RenderState,
        kind: TimerEngine.TransitionKind,
        continuesAutomatically: Bool = true
    ) {
        let boundaries: [PhaseBoundary]
        if case .running(_, let phaseEnd) = render {
            boundaries = [PhaseBoundary(phase: phase, sessionIndex: sessionIndex, phaseEnd: phaseEnd)]
        } else {
            boundaries = []
        }
        submit(
            phase: phase,
            sessionIndex: sessionIndex,
            sessionsPerCycle: TimerSettings.classicSessionsPerCycle,
            render: render,
            kind: kind,
            continuesAutomatically: continuesAutomatically,
            upcomingBoundaries: boundaries
        )
    }
}

@MainActor
private func waitForSuspendedFakeOperation(_ condition: @escaping () -> Bool) async {
    for _ in 0..<1_000 {
        if condition() { return }
        try? await Task.sleep(for: .milliseconds(10))
    }
    XCTFail("Timed out waiting for the fake operation to suspend")
}

#if canImport(ActivityKit) && !os(macOS)
nonisolated private final class RecordingLiveActivityCancellationWaiter: LiveActivityCancellationWaiting, @unchecked Sendable {
    private let lock = NSLock()
    private let onWait: @Sendable () -> Void
    private var count = 0

    init(onWait: @escaping @Sendable () -> Void = {}) {
        self.onWait = onWait
    }

    var waitCount: Int { lock.withLock { count } }

    func wait() async {
        lock.withLock { count += 1 }
        onWait()
    }
}

// All mutable state is private and accessed only while holding lock.
nonisolated private final class RecordingLiveActivityPublisher: LiveActivityPublishing, @unchecked Sendable {
    struct Publication: Equatable {
        let action: String
        let content: PassataActivityAttributes.ContentState?
        let staleDate: Date?
    }

    struct Snapshot {
        let requestCount: Int
        let requestFailureCount: Int
        let visibilityRefusalCount: Int
        let updateAttemptCount: Int
        let pendingUpdateRejectionCount: Int
        let updatedPendingAlertPhases: [Phase]
        let updateCount: Int
        let updateSuspended: Bool
        let endCount: Int
        let activeLookupCount: Int
        let activityCount: Int
        let activityIDs: [String]
        let activities: [LiveActivityActivitySnapshot]
        let requestedAlertPhases: [Phase?]
        let actions: [String]
        let publications: [Publication]
    }

    private let lock = NSLock()
    private var requestCount = 0
    private var updateAttemptCount = 0
    private var pendingUpdateRejectionCount = 0
    private var updatedPendingAlertPhases: [Phase] = []
    private var updateCount = 0
    private var updateSuspended = false
    private var endCount = 0
    private var activities: [LiveActivityActivitySnapshot] = []
    private var nextIdentifier = 0
    private var requestedAlertPhases: [Phase?] = []
    private var actions: [String] = []
    private var publications: [Publication] = []
    private var failNextRequest: Bool
    private let refusingRequestNumbers: Set<Int>
    private let capacityRefusingRequestNumbers: Set<Int>
    private let maximumActivityCount: Int?
    private var requestFailureCount = 0
    private var visibilityRefusalCount = 0
    private var shouldRefuseNextRequestForVisibility = false
    private var activeLookupCount = 0
    private var shouldSuspendNextActiveLookup = false
    private var suspendedActiveLookup: CheckedContinuation<Void, Never>?
    private var shouldSuspendNextUpdate = false
    private var suspendedUpdate: CheckedContinuation<Void, Never>?
    private enum RequestError: Error { case unavailable, visibility }

    init(
        active: Bool = false,
        failNextRequest: Bool = false,
        refusingRequestNumbers: Set<Int> = [],
        capacityRefusingRequestNumbers: Set<Int> = [],
        maximumActivityCount: Int? = nil
    ) {
        self.failNextRequest = failNextRequest
        self.refusingRequestNumbers = refusingRequestNumbers
        self.capacityRefusingRequestNumbers = capacityRefusingRequestNumbers
        self.maximumActivityCount = maximumActivityCount
        if active { setActive(true) }
    }

    func setActivities(_ activities: [LiveActivityActivitySnapshot]) {
        lock.withLock { self.activities = activities }
    }

    func refuseNextRequestForVisibility() {
        lock.withLock { shouldRefuseNextRequestForVisibility = true }
    }

    func setActivityLifecycle(_ id: String, lifecycle: PlannedActivityLifecycle) {
        lock.withLock {
            guard let index = activities.firstIndex(where: { $0.id == id }) else { return }
            activities[index] = LiveActivityActivitySnapshot(
                id: id,
                lifecycle: lifecycle,
                card: activities[index].card
            )
        }
    }

    func activateOccurrence(phase: Phase, sessionIndex: Int, phaseStart: Date) {
        lock.withLock {
            guard let index = activities.firstIndex(where: {
                $0.card.phase == phase
                    && $0.card.sessionIndex == sessionIndex
                    && abs($0.card.relevanceDate.timeIntervalSince(phaseStart)) <= 0.5
            }) else { return }
            activities[index] = LiveActivityActivitySnapshot(
                id: activities[index].id,
                lifecycle: .active,
                card: activities[index].card
            )
        }
    }

    func setActive(_ value: Bool) {
        lock.withLock {
            if value, activities.isEmpty {
                let start = Date(timeIntervalSinceReferenceDate: 100)
                let card = LiveActivityCardPlan(
                    phase: .focus,
                    sessionIndex: 1,
                    sessionsPerCycle: 4,
                    render: .running(phaseStart: start, phaseEnd: start.addingTimeInterval(120)),
                    followUp: nil,
                    relevanceDate: start
                )
                activities = [LiveActivityActivitySnapshot(id: "seeded", lifecycle: .active, card: card)]
            } else if !value {
                activities.removeAll()
            }
        }
    }

    func suspendNextHasActiveLookup() {
        lock.withLock { shouldSuspendNextActiveLookup = true }
    }

    func resumeSuspendedHasActiveLookup() {
        let continuation = lock.withLock {
            defer { suspendedActiveLookup = nil }
            return suspendedActiveLookup
        }
        continuation?.resume()
    }

    func suspendNextUpdate() {
        lock.withLock { shouldSuspendNextUpdate = true }
    }

    func resumeSuspendedUpdate() {
        let continuation = lock.withLock {
            defer {
                suspendedUpdate = nil
                updateSuspended = false
            }
            return suspendedUpdate
        }
        continuation?.resume()
    }

    func snapshot() -> Snapshot {
        lock.withLock {
            Snapshot(
                requestCount: requestCount,
                requestFailureCount: requestFailureCount,
                visibilityRefusalCount: visibilityRefusalCount,
                updateAttemptCount: updateAttemptCount,
                pendingUpdateRejectionCount: pendingUpdateRejectionCount,
                updatedPendingAlertPhases: updatedPendingAlertPhases,
                updateCount: updateCount,
                updateSuspended: updateSuspended,
                endCount: endCount,
                activeLookupCount: activeLookupCount,
                activityCount: activities.count,
                activityIDs: activities.map(\.id),
                activities: activities,
                requestedAlertPhases: requestedAlertPhases,
                actions: actions,
                publications: publications
            )
        }
    }

    func hasActiveActivity() async -> Bool {
        let shouldSuspend = lock.withLock {
            let shouldSuspend = shouldSuspendNextActiveLookup
            shouldSuspendNextActiveLookup = false
            return shouldSuspend
        }
        if shouldSuspend {
            await withCheckedContinuation { continuation in
                lock.withLock {
                    activeLookupCount += 1
                    suspendedActiveLookup = continuation
                }
            }
        } else {
            lock.withLock { activeLookupCount += 1 }
        }
        return lock.withLock { activities.contains { $0.lifecycle != .pending } }
    }

    func activities() async -> [LiveActivityActivitySnapshot] {
        let shouldSuspend = lock.withLock {
            let shouldSuspend = shouldSuspendNextActiveLookup
            shouldSuspendNextActiveLookup = false
            activeLookupCount += 1
            return shouldSuspend
        }
        if shouldSuspend {
            await withCheckedContinuation { continuation in
                lock.withLock { suspendedActiveLookup = continuation }
            }
        }
        return lock.withLock { activities }
    }

    func request(_ card: LiveActivityCardPlan) throws -> String {
        try lock.withLock {
            requestCount += 1
            actions.append("request")
            requestedAlertPhases.append(card.alertPhase)
            let content = Self.content(for: card)
            let staleDate = card.staleDate
            publications.append(.init(action: "request", content: content, staleDate: staleDate))
            if capacityRefusingRequestNumbers.contains(requestCount) {
                requestFailureCount += 1
                throw LiveActivityBookingRefusal.capacityLimit
            }
            if shouldRefuseNextRequestForVisibility {
                shouldRefuseNextRequestForVisibility = false
                visibilityRefusalCount += 1
                requestFailureCount += 1
                throw RequestError.visibility
            }
            if let maximumActivityCount, activities.count >= maximumActivityCount {
                requestFailureCount += 1
                throw LiveActivityBookingRefusal.capacityLimit
            }
            if failNextRequest || refusingRequestNumbers.contains(requestCount) {
                failNextRequest = false
                requestFailureCount += 1
                throw RequestError.unavailable
            }
            nextIdentifier += 1
            let identifier = "activity-\(nextIdentifier)"
            let lifecycle: PlannedActivityLifecycle = card.relevanceDate > .now ? .pending : .active
            activities.append(.init(id: identifier, lifecycle: lifecycle, card: card))
            return identifier
        }
    }

    func update(activityID: String, card: LiveActivityCardPlan, alertPhase: Phase?) async -> Bool {
        let disposition = lock.withLock { () -> (shouldSuspend: Bool, wasRejected: Bool) in
            updateAttemptCount += 1
            guard let activity = activities.first(where: { $0.id == activityID }) else { return (false, true) }
            guard activity.lifecycle != .pending || alertPhase != nil else {
                pendingUpdateRejectionCount += 1
                actions.append("reject-pending-update")
                return (false, true)
            }
            if activity.lifecycle == .pending, let alertPhase {
                updatedPendingAlertPhases.append(alertPhase)
            }
            let shouldSuspend = shouldSuspendNextUpdate
            shouldSuspendNextUpdate = false
            return (shouldSuspend, false)
        }
        guard !disposition.wasRejected else { return false }
        if disposition.shouldSuspend {
            await withCheckedContinuation { continuation in
                lock.withLock {
                    updateSuspended = true
                    suspendedUpdate = continuation
                }
            }
        }
        return lock.withLock {
            guard let index = activities.firstIndex(where: { $0.id == activityID }) else { return false }
            updateCount += 1
            actions.append("update")
            publications.append(.init(action: "update", content: Self.content(for: card), staleDate: card.staleDate))
            let lifecycle = activities[index].lifecycle
            activities[index] = LiveActivityActivitySnapshot(id: activityID, lifecycle: lifecycle, card: card)
            return true
        }
    }

    func end(activityID: String) async {
        lock.withLock {
            guard let index = activities.firstIndex(where: { $0.id == activityID }) else { return }
            let content = Self.content(for: activities[index].card)
            endCount += 1
            actions.append("end")
            publications.append(.init(action: "end", content: content, staleDate: nil))
            activities.remove(at: index)
        }
    }

    private static func content(for card: LiveActivityCardPlan) -> PassataActivityAttributes.ContentState {
        PassataActivityAttributes.ContentState(
            phase: card.phase,
            sessionIndex: card.sessionIndex,
            sessionsPerCycle: card.sessionsPerCycle,
            render: card.render,
            followUp: card.followUp
        )
    }
}

#endif

// All mutable state is private and accessed only while holding lock.
nonisolated private final class RecordingPhaseCompletionNotifier: PhaseCompletionNotifying, @unchecked Sendable {
    enum Action: Equatable {
        case schedule(phase: Phase, deadline: Date)
        case cancel
    }

    struct Snapshot {
        let scheduleCount: Int
        let cancelCount: Int
        let scheduleSuspended: Bool
        let scheduledPhases: [Phase]
        let scheduledDeadlines: [Date]
        let actions: [Action]
        let scheduledChains: [([PhaseBoundary], CycleRules, PhaseNotificationChoices)]
    }

    private let lock = NSLock()
    private var scheduleCount = 0
    private var cancelCount = 0
    private var scheduledPhases: [Phase] = []
    private var scheduledDeadlines: [Date] = []
    private var actions: [Action] = []
    private var scheduledChains: [([PhaseBoundary], CycleRules, PhaseNotificationChoices)] = []
    private var shouldSuspendNextSchedule = false
    private var scheduleSuspended = false
    private var suspendedSchedule: CheckedContinuation<Void, Never>?

    func suspendNextSchedule() {
        lock.withLock { shouldSuspendNextSchedule = true }
    }

    func resumeSuspendedSchedule() {
        let continuation = lock.withLock {
            defer {
                suspendedSchedule = nil
                scheduleSuspended = false
            }
            return suspendedSchedule
        }
        continuation?.resume()
    }

    func snapshot() -> Snapshot {
        lock.withLock {
            Snapshot(
                scheduleCount: scheduleCount,
                cancelCount: cancelCount,
                scheduleSuspended: scheduleSuspended,
                scheduledPhases: scheduledPhases,
                scheduledDeadlines: scheduledDeadlines,
                actions: actions,
                scheduledChains: scheduledChains
            )
        }
    }

    func scheduleChain(
        _ boundaries: [PhaseBoundary],
        cycleRules: CycleRules,
        choices: PhaseNotificationChoices
    ) async {
        let shouldSuspend = lock.withLock {
            let shouldSuspend = shouldSuspendNextSchedule
            shouldSuspendNextSchedule = false
            return shouldSuspend
        }
        if shouldSuspend {
            await withCheckedContinuation { continuation in
                lock.withLock {
                    scheduleSuspended = true
                    suspendedSchedule = continuation
                }
            }
        }
        lock.withLock {
            scheduledChains.append((boundaries, cycleRules, choices))
            for boundary in boundaries {
                scheduleCount += 1
                scheduledPhases.append(boundary.phase)
                scheduledDeadlines.append(boundary.phaseEnd)
                actions.append(.schedule(phase: boundary.phase, deadline: boundary.phaseEnd))
            }
        }
    }

    func cancelPending() async {
        lock.withLock {
            cancelCount += 1
            actions.append(.cancel)
        }
    }
}

private extension PhaseCompletionController {
    nonisolated func submit(
        phase: Phase,
        sessionIndex: Int,
        sessionsPerCycle: Int,
        render: RenderState,
        kind: TimerEngine.TransitionKind,
        continuesAutomatically: Bool,
        upcomingBoundaries: [PhaseBoundary],
        cycleRules: CycleRules? = nil,
        notificationChoices: PhaseNotificationChoices = PhaseNotificationChoices()
    ) {
        let rules = cycleRules ?? CycleRules(
            sessionsPerCycle: sessionsPerCycle,
            autoStartBreaks: continuesAutomatically,
            autoStartFocus: continuesAutomatically
        )
        submit(
            state: TimerSyncState(
                phase: phase,
                sessionIndex: sessionIndex,
                render: render,
                cycleRules: rules,
                upcomingBoundaries: upcomingBoundaries
            ),
            kind: kind,
            notificationChoices: notificationChoices
        )
    }
}
