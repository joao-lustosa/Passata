import Foundation
import XCTest
@testable import Passata

@MainActor
final class PhaseCompletionControllerTests: XCTestCase {
    func testUnansweredAuthorizationPromptDoesNotBlockPauseOrFlush() async {
        let notifier = RecordingPhaseCompletionNotifier()
        notifier.requireAuthorizationAndSuspendPrompt()
        let controller = PhaseCompletionController(notifier: notifier)
        let deadline = Date(timeIntervalSinceReferenceDate: 220)
        let running = RenderState.running(
            phaseStart: Date(timeIntervalSinceReferenceDate: 100),
            phaseEnd: deadline
        )
        let paused = RenderState.paused(remainingSeconds: 60, phaseDurationSeconds: 120)

        controller.submit(
            state: notificationSyncState(phase: .focus, sessionIndex: 1, render: running, cycleRules: CycleRules(sessionsPerCycle: 4), upcomingBoundaries: [PhaseBoundary(phase: .focus, sessionIndex: 1, phaseEnd: deadline)]),
            kind: .started
        )
        await waitForSuspendedFakeOperation { notifier.snapshot().authorizationSuspended }
        controller.submit(
            state: notificationSyncState(phase: .focus, sessionIndex: 1, render: paused, cycleRules: CycleRules(sessionsPerCycle: 4), upcomingBoundaries: []),
            kind: .paused
        )

        var pauseFlushCompleted = false
        let flushTask = Task {
            await controller.flush()
            pauseFlushCompleted = true
        }
        for _ in 0..<20 { await Task.yield() }
        let didFlushWhilePromptWasOpen = pauseFlushCompleted

        await flushTask.value
        notifier.resumeAuthorizationPrompt(granted: true)
        await waitForSuspendedFakeOperation { notifier.snapshot().authorizationCompleted }
        await controller.flush()

        XCTAssertTrue(didFlushWhilePromptWasOpen, "A permission prompt must not hold the controller's event consumer while Pause is queued.")
        XCTAssertEqual(notifier.snapshot().actions, [.cancel])
    }

    func testUnansweredAuthorizationPromptUsesOnlyLatestResumedSchedule() async {
        let notifier = RecordingPhaseCompletionNotifier()
        notifier.requireAuthorizationAndSuspendPrompt()
        let controller = PhaseCompletionController(notifier: notifier)
        let initialDeadline = Date(timeIntervalSinceReferenceDate: 220)
        let resumedDeadline = Date(timeIntervalSinceReferenceDate: 360)

        controller.submit(
            state: notificationSyncState(
                phase: .focus,
                sessionIndex: 1,
                render: .running(phaseStart: Date(timeIntervalSinceReferenceDate: 100), phaseEnd: initialDeadline),
                cycleRules: CycleRules(sessionsPerCycle: 4),
                upcomingBoundaries: [PhaseBoundary(phase: .focus, sessionIndex: 1, phaseEnd: initialDeadline)]
            ),
            kind: .started
        )
        await waitForSuspendedFakeOperation { notifier.snapshot().authorizationSuspended }
        controller.submit(
            state: notificationSyncState(phase: .focus, sessionIndex: 1, render: .paused(remainingSeconds: 60, phaseDurationSeconds: 120), cycleRules: CycleRules(sessionsPerCycle: 4), upcomingBoundaries: []),
            kind: .paused
        )
        controller.submit(
            state: notificationSyncState(
                phase: .focus,
                sessionIndex: 1,
                render: .running(phaseStart: Date(timeIntervalSinceReferenceDate: 240), phaseEnd: resumedDeadline),
                cycleRules: CycleRules(sessionsPerCycle: 4),
                upcomingBoundaries: [PhaseBoundary(phase: .focus, sessionIndex: 1, phaseEnd: resumedDeadline)]
            ),
            kind: .resumed
        )
        await controller.flush()

        notifier.resumeAuthorizationPrompt(granted: true)
        await waitForSuspendedFakeOperation { notifier.snapshot().authorizationCompleted }
        await controller.flush()

        let snapshot = notifier.snapshot()
        XCTAssertEqual(snapshot.authorizationRequestCount, 1)
        XCTAssertEqual(snapshot.scheduledDeadlines, [resumedDeadline])
        XCTAssertEqual(snapshot.actions, [.cancel, .schedule(phase: .focus, deadline: resumedDeadline)])
    }

    func testTurningChoicesOffWhileAuthorizationPromptIsOpenSchedulesNothing() async {
        let notifier = RecordingPhaseCompletionNotifier()
        notifier.requireAuthorizationAndSuspendPrompt()
        let controller = PhaseCompletionController(notifier: notifier)
        let deadline = Date(timeIntervalSinceReferenceDate: 220)
        controller.submit(
            state: notificationSyncState(phase: .focus, sessionIndex: 1, render: .running(phaseStart: Date(timeIntervalSinceReferenceDate: 100), phaseEnd: deadline), cycleRules: CycleRules(sessionsPerCycle: 4), upcomingBoundaries: [PhaseBoundary(phase: .focus, sessionIndex: 1, phaseEnd: deadline)]),
            kind: .started
        )
        await waitForSuspendedFakeOperation { notifier.snapshot().authorizationSuspended }
        var choices = PhaseNotificationChoices()
        choices.focus = false
        choices.breakCompletion = false
        choices.cycle = false
        controller.updateNotificationChoices(choices)
        await controller.flush()

        notifier.resumeAuthorizationPrompt(granted: true)
        await waitForSuspendedFakeOperation { notifier.snapshot().authorizationCompleted }
        await controller.flush()

        XCTAssertEqual(notifier.snapshot().authorizationRequestCount, 1)
        XCTAssertTrue(notifier.snapshot().scheduledDeadlines.isEmpty)
    }

    func testDeniedAuthorizationPromptSchedulesNothing() async {
        let notifier = RecordingPhaseCompletionNotifier()
        notifier.requireAuthorizationAndSuspendPrompt()
        let controller = PhaseCompletionController(notifier: notifier)
        let deadline = Date(timeIntervalSinceReferenceDate: 220)
        controller.submit(
            state: notificationSyncState(phase: .focus, sessionIndex: 1, render: .running(phaseStart: Date(timeIntervalSinceReferenceDate: 100), phaseEnd: deadline), cycleRules: CycleRules(sessionsPerCycle: 4), upcomingBoundaries: [PhaseBoundary(phase: .focus, sessionIndex: 1, phaseEnd: deadline)]),
            kind: .started
        )
        await waitForSuspendedFakeOperation { notifier.snapshot().authorizationSuspended }
        notifier.resumeAuthorizationPrompt(granted: false)
        await waitForSuspendedFakeOperation { notifier.snapshot().authorizationCompleted }
        await controller.flush()

        XCTAssertEqual(notifier.snapshot().authorizationRequestCount, 1)
        XCTAssertTrue(notifier.snapshot().scheduledDeadlines.isEmpty)
    }

    func testFlushWaitsUntilPreviouslySubmittedNotificationScheduleFinishes() async {
        let notifier = RecordingPhaseCompletionNotifier()
        notifier.suspendNextSchedule()
        let controller = PhaseCompletionController(notifier: notifier)
        let deadline = Date(timeIntervalSinceReferenceDate: 220)
        controller.submit(state: notificationSyncState(phase: .focus, sessionIndex: 1, render: .running(
                phaseStart: Date(timeIntervalSinceReferenceDate: 100),
                phaseEnd: deadline
            ), cycleRules: CycleRules(sessionsPerCycle: 4, autoStartBreaks: true, autoStartFocus: true), upcomingBoundaries: [PhaseBoundary(phase: .focus, sessionIndex: 1, phaseEnd: deadline)]), kind: .started)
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
            controller.submit(state: notificationSyncState(phase: .focus, sessionIndex: 1, render: render, cycleRules: CycleRules(sessionsPerCycle: TimerSettings.classicSessionsPerCycle), upcomingBoundaries: nil), kind: kind)
        }

        for kind: TimerEngine.TransitionKind in [.started, .resumed, .startedNext] {
            for render in [idle, paused, .complete] {
                controller.submit(state: notificationSyncState(phase: .focus, sessionIndex: 1, render: render, cycleRules: CycleRules(sessionsPerCycle: TimerSettings.classicSessionsPerCycle), upcomingBoundaries: nil), kind: kind)
            }
        }
        // A distinct trailing schedule proves all preceding no-op events were consumed.
        let finalDeadline = Date(timeIntervalSinceReferenceDate: 400)
        controller.submit(state: notificationSyncState(phase: .shortBreak, sessionIndex: 2, render: .running(phaseStart: deadline, phaseEnd: finalDeadline), cycleRules: CycleRules(sessionsPerCycle: TimerSettings.classicSessionsPerCycle), upcomingBoundaries: nil), kind: .startedNext)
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

        controller.submit(state: notificationSyncState(phase: .focus, sessionIndex: 1, render: running, cycleRules: CycleRules(sessionsPerCycle: TimerSettings.classicSessionsPerCycle), upcomingBoundaries: nil), kind: .started)
        controller.submit(state: notificationSyncState(phase: .focus, sessionIndex: 1, render: resumed, cycleRules: CycleRules(sessionsPerCycle: TimerSettings.classicSessionsPerCycle), upcomingBoundaries: nil), kind: .resumed)
        controller.submit(state: notificationSyncState(phase: .focus, sessionIndex: 1, render: running, cycleRules: CycleRules(sessionsPerCycle: TimerSettings.classicSessionsPerCycle), upcomingBoundaries: nil), kind: .reanchored)
        controller.submit(state: notificationSyncState(phase: .shortBreak, sessionIndex: 1, render: running, cycleRules: CycleRules(sessionsPerCycle: TimerSettings.classicSessionsPerCycle), upcomingBoundaries: nil), kind: .startedNext)
        controller.submit(state: notificationSyncState(phase: .focus, sessionIndex: 1, render: resumed, cycleRules: CycleRules(sessionsPerCycle: TimerSettings.classicSessionsPerCycle), upcomingBoundaries: nil), kind: .reconciled)
        await controller.flush()
        XCTAssertEqual(notifier.snapshot().scheduledPhases, [.focus, .focus, .focus, .shortBreak, .focus])
        XCTAssertEqual(notifier.snapshot().scheduledDeadlines, [220, 280, 220, 220, 280].map {
            Date(timeIntervalSinceReferenceDate: $0)
        })

        controller.submit(state: notificationSyncState(phase: .focus, sessionIndex: 1, render: staticRender, cycleRules: CycleRules(sessionsPerCycle: TimerSettings.classicSessionsPerCycle), upcomingBoundaries: nil), kind: .paused)
        controller.submit(state: notificationSyncState(phase: .focus, sessionIndex: 1, render: staticRender, cycleRules: CycleRules(sessionsPerCycle: TimerSettings.classicSessionsPerCycle), upcomingBoundaries: nil), kind: .reanchored)
        controller.submit(state: notificationSyncState(phase: .focus, sessionIndex: 1, render: staticRender, cycleRules: CycleRules(sessionsPerCycle: TimerSettings.classicSessionsPerCycle), upcomingBoundaries: nil), kind: .reset)
        controller.submit(state: notificationSyncState(phase: .shortBreak, sessionIndex: 1, render: .idle(phaseDurationSeconds: 60), cycleRules: CycleRules(sessionsPerCycle: TimerSettings.classicSessionsPerCycle), upcomingBoundaries: nil), kind: .skipped)
        controller.submit(state: notificationSyncState(phase: .shortBreak, sessionIndex: 1, render: .complete, cycleRules: CycleRules(sessionsPerCycle: TimerSettings.classicSessionsPerCycle, autoStartBreaks: false, autoStartFocus: false), upcomingBoundaries: nil), kind: .completed)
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
                controller.submit(state: notificationSyncState(phase: .focus, sessionIndex: 1, render: running, cycleRules: rules, upcomingBoundaries: boundaries), kind: kind, notificationChoices: choices)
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
        controller.submit(state: notificationSyncState(phase: .focus, sessionIndex: 1, render: .running(
                phaseStart: Date(timeIntervalSinceReferenceDate: 100),
                phaseEnd: Date(timeIntervalSinceReferenceDate: 220)
            ), cycleRules: CycleRules(sessionsPerCycle: 4, autoStartBreaks: true, autoStartFocus: true), upcomingBoundaries: boundaries), kind: .started)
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




private func notificationSyncState(
    phase: Phase,
    sessionIndex: Int,
    render: RenderState,
    cycleRules: CycleRules,
    upcomingBoundaries: [PhaseBoundary]? = nil
) -> TimerSyncState {
    let boundaries = upcomingBoundaries ?? {
        guard case .running(_, let phaseEnd) = render else { return [] }
        return [PhaseBoundary(phase: phase, sessionIndex: sessionIndex, phaseEnd: phaseEnd)]
    }()
    return timerSyncState(
        phase: phase,
        sessionIndex: sessionIndex,
        render: render,
        cycleRules: cycleRules,
        upcomingBoundaries: boundaries
    )
}

@MainActor
private func waitForSuspendedFakeOperation(_ condition: @escaping () -> Bool) async {
    for _ in 0..<1_000 {
        if condition() { return }
        try? await Task.sleep(for: .milliseconds(10))
    }
    XCTFail("Timed out waiting for the fake operation to suspend")
}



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
        let authorizationRequestCount: Int
        let authorizationSuspended: Bool
        let authorizationCompleted: Bool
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
    private var authorizationRequired = false
    private var authorized = true
    private var shouldSuspendAuthorization = false
    private var authorizationSuspended = false
    private var authorizationCompleted = false
    private var authorizationRequestCount = 0
    private var suspendedAuthorization: CheckedContinuation<Bool, Never>?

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

    func requireAuthorizationAndSuspendPrompt() {
        lock.withLock {
            authorizationRequired = true
            authorized = false
            shouldSuspendAuthorization = true
        }
    }

    func resumeAuthorizationPrompt(granted: Bool) {
        let continuation = lock.withLock {
            defer {
                suspendedAuthorization = nil
                authorizationSuspended = false
            }
            return suspendedAuthorization
        }
        continuation?.resume(returning: granted)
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
                scheduledChains: scheduledChains,
                authorizationRequestCount: authorizationRequestCount,
                authorizationSuspended: authorizationSuspended,
                authorizationCompleted: authorizationCompleted
            )
        }
    }

    func scheduleChain(
        _ boundaries: [PhaseBoundary],
        cycleRules: CycleRules,
        choices: PhaseNotificationChoices
    ) async -> PhaseCompletionScheduleResult {
        lock.withLock { scheduledChains.append((boundaries, cycleRules, choices)) }
        let selectedBoundaries = boundaries.filter { boundary in
            choices.isEnabled(for: PhaseNotificationKind.forCompletedBoundary(boundary, cycleRules: cycleRules))
        }
        guard !selectedBoundaries.isEmpty else { return .completed }
        let needsAuthorization = lock.withLock { authorizationRequired && !authorized }
        if needsAuthorization { return .authorizationRequired }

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
            for boundary in selectedBoundaries {
                scheduleCount += 1
                scheduledPhases.append(boundary.phase)
                scheduledDeadlines.append(boundary.phaseEnd)
                actions.append(.schedule(phase: boundary.phase, deadline: boundary.phaseEnd))
            }
        }
        return .completed
    }

    func requestAuthorization() async -> Bool {
        let shouldSuspend = lock.withLock {
            authorizationRequestCount += 1
            let shouldSuspend = shouldSuspendAuthorization
            shouldSuspendAuthorization = false
            if shouldSuspend { authorizationSuspended = true }
            return shouldSuspend
        }
        let granted: Bool
        if shouldSuspend {
            granted = await withCheckedContinuation { continuation in
                lock.withLock { suspendedAuthorization = continuation }
            }
        } else {
            granted = false
        }
        lock.withLock {
            authorized = granted
            authorizationCompleted = true
        }
        return granted
    }

    func cancelPending() async {
        lock.withLock {
            cancelCount += 1
            actions.append(.cancel)
        }
    }
}
