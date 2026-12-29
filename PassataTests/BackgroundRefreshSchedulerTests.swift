#if os(iOS)
import Foundation
import XCTest
@testable import Passata

@MainActor
final class BackgroundRefreshSchedulerTests: XCTestCase {
    func testRunningTimerSchedulesRefreshAtItsPhaseEnd() throws {
        let now = Date(timeIntervalSinceReferenceDate: 20_000)
        let engine = makeEngine(now: now)
        engine.start()
        guard case .running(_, let phaseEnd) = engine.currentRenderState else {
            return XCTFail("The timer should be running")
        }
        let scheduler = RecordingBackgroundRefreshTaskScheduler()

        BackgroundRefreshScheduler.schedule(for: engine, now: now, taskScheduler: scheduler)

        XCTAssertEqual(scheduler.cancelledIdentifiers, [BackgroundRefreshScheduler.identifier])
        XCTAssertEqual(scheduler.submissions, [phaseEnd])
        XCTAssertEqual(scheduler.submittedIdentifiers, [BackgroundRefreshScheduler.identifier])
    }

    func testAutomaticallyContinuingCompletionSchedulesNearTermRefresh() {
        let now = Date(timeIntervalSinceReferenceDate: 20_000)
        let engine = makeEngine(
            now: now,
            snapshot: TimerSnapshot(
                phase: .focus,
                status: .complete,
                sessionIndex: 1,
                endDate: nil,
                pausedRemaining: nil
            )
        )
        let scheduler = RecordingBackgroundRefreshTaskScheduler()

        BackgroundRefreshScheduler.schedule(for: engine, now: now, taskScheduler: scheduler)

        XCTAssertEqual(scheduler.submissions, [now.addingTimeInterval(3)])
    }

    func testIdlePausedAndNonContinuingCompletionOnlyCancelExistingRequest() {
        let now = Date(timeIntervalSinceReferenceDate: 20_000)
        let cases: [(TimerSnapshot?, (TimerEngine) -> Void)] = [
            (nil, { _ in }),
            (nil, { $0.start(); $0.pause() }),
            (TimerSnapshot(phase: .focus, status: .complete, sessionIndex: 1, endDate: nil, pausedRemaining: nil), { _ in })
        ]
        for (snapshot, prepare) in cases {
            let engine = makeEngine(now: now, snapshot: snapshot, autoStartNext: snapshot != nil ? false : true)
            prepare(engine)
            let scheduler = RecordingBackgroundRefreshTaskScheduler()

            BackgroundRefreshScheduler.schedule(for: engine, now: now, taskScheduler: scheduler)

            XCTAssertEqual(scheduler.cancelledIdentifiers, [BackgroundRefreshScheduler.identifier])
            XCTAssertTrue(scheduler.submissions.isEmpty)
        }
    }

    func testReconcileRefreshesExpiredTimerBeforeScheduling() throws {
        let now = Date(timeIntervalSinceReferenceDate: 20_000)
        let clock = TestDateProvider(now: now)
        let engine = TimerEngine(
            durationProvider: TestDurationProvider(autoStartNext: false),
            dateProvider: clock,
            persister: TestTimerStateStore()
        )
        engine.start()
        guard case .running(_, let phaseEnd) = engine.currentRenderState else {
            return XCTFail("The timer should be running")
        }
        clock.now = phaseEnd
        let scheduler = RecordingBackgroundRefreshTaskScheduler()

        BackgroundRefreshScheduler.reconcile(engine, now: phaseEnd, taskScheduler: scheduler)

        XCTAssertEqual(engine.status, .complete)
        XCTAssertTrue(scheduler.submissions.isEmpty)
        XCTAssertEqual(scheduler.cancelledIdentifiers, [BackgroundRefreshScheduler.identifier])
    }

    func testSubmissionFailureDoesNotEscapeScheduler() {
        let now = Date(timeIntervalSinceReferenceDate: 20_000)
        let engine = makeEngine(now: now)
        engine.start()
        let scheduler = RecordingBackgroundRefreshTaskScheduler()
        scheduler.shouldThrow = true

        BackgroundRefreshScheduler.schedule(for: engine, now: now, taskScheduler: scheduler)

        XCTAssertEqual(scheduler.submissions.count, 1)
        XCTAssertEqual(scheduler.cancelledIdentifiers, [BackgroundRefreshScheduler.identifier])
    }

    private func makeEngine(
        now: Date,
        snapshot: TimerSnapshot? = nil,
        autoStartNext: Bool = true
    ) -> TimerEngine {
        TimerEngine(
            durationProvider: TestDurationProvider(autoStartNext: autoStartNext),
            dateProvider: TestDateProvider(now: now),
            persister: TestTimerStateStore(snapshot: snapshot)
        )
    }
}

@MainActor
private final class RecordingBackgroundRefreshTaskScheduler: BackgroundRefreshTaskScheduling {
    private(set) var cancelledIdentifiers: [String] = []
    private(set) var submittedIdentifiers: [String] = []
    private(set) var submissions: [Date] = []
    var shouldThrow = false

    func cancel(taskRequestWithIdentifier identifier: String) {
        cancelledIdentifiers.append(identifier)
    }

    func submit(taskRequestWithIdentifier identifier: String, earliestBeginDate: Date) throws {
        submittedIdentifiers.append(identifier)
        submissions.append(earliestBeginDate)
        if shouldThrow { throw TestSchedulerError.unavailable }
    }

    private enum TestSchedulerError: Error { case unavailable }
}
#endif
