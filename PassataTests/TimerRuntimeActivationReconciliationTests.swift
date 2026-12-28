import Foundation
import XCTest
@testable import Passata

@MainActor
final class TimerRuntimeActivationReconciliationTests: XCTestCase {
    func testActivationSubmitsFreshStateAfterLiveActivityReconciliationWaits() async {
        let actions: [(String, (TimerEngine) -> Void)] = [
            ("pause", { $0.pause() }),
            ("restart cycle", { $0.restartCycle() }),
            ("skip", { $0.onSkip() })
        ]

        for (name, action) in actions {
            let now = Date(timeIntervalSinceReferenceDate: 10_000)
            let engine = TimerEngine(
                durationProvider: TestDurationProvider(),
                dateProvider: TestDateProvider(now: now),
                persister: TestTimerStateStore()
            )
            engine.start()
            let settingsStore = TimerSettingsStore(persister: ActivationSettingsPersister())
            let gate = SuspendedLiveActivityReconciliation()
            var submittedState: TimerSyncState?
            var submittedChoices: PhaseNotificationChoices?
            var flushOrder: [String] = []

            let reconciliation = Task { @MainActor in
                await TimerRuntimeActivationReconciliation.run(
                    engine: engine,
                    reconcileLiveActivity: { _ in await gate.wait() },
                    submitNotifications: { state in
                        submittedState = state
                        submittedChoices = settingsStore.settings.notificationChoices
                    },
                    flushLiveActivities: { flushOrder.append("activities") },
                    flushNotifications: { flushOrder.append("notifications") }
                )
            }
            await gate.waitUntilSuspended()

            action(engine)
            settingsStore.setNotificationsEnabled(false, for: .focus)
            gate.resume()
            await reconciliation.value

            XCTAssertEqual(submittedState, engine.syncState, name)
            XCTAssertEqual(submittedChoices, settingsStore.settings.notificationChoices, name)
            XCTAssertFalse(submittedChoices?.focus ?? true, name)
            XCTAssertEqual(flushOrder, ["activities", "notifications"], name)
        }
    }

    func testAutomaticCompletionFlushesWithoutReconcilingVisibleActivity() async {
        let now = Date(timeIntervalSinceReferenceDate: 10_000)
        let clock = TestDateProvider(now: now)
        let engine = TimerEngine(
            durationProvider: TestDurationProvider(),
            dateProvider: clock,
            persister: TestTimerStateStore()
        )
        engine.start()
        guard case .running(_, let phaseEnd) = engine.currentRenderState else {
            return XCTFail("The timer should be running")
        }
        clock.now = phaseEnd
        engine.checkForCompletion()

        var reconciled = false
        var flushOrder: [String] = []
        await TimerRuntimeActivationReconciliation.run(
            engine: engine,
            reconcileLiveActivity: { _ in reconciled = true },
            submitNotifications: { _ in XCTFail("Automatic completion should not resubmit notifications") },
            flushLiveActivities: { flushOrder.append("activities") },
            flushNotifications: { flushOrder.append("notifications") }
        )

        XCTAssertFalse(reconciled)
        XCTAssertEqual(flushOrder, ["activities", "notifications"])
    }
}

@MainActor
private final class SuspendedLiveActivityReconciliation {
    private var continuation: CheckedContinuation<Void, Never>?
    private(set) var isSuspended = false

    func wait() async {
        await withCheckedContinuation { continuation in
            self.continuation = continuation
            isSuspended = true
        }
    }

    func waitUntilSuspended() async {
        for _ in 0..<10_000 where !isSuspended { await Task.yield() }
        XCTAssertTrue(isSuspended, "Timed out waiting for Live Activity reconciliation to suspend")
    }

    func resume() {
        continuation?.resume()
        continuation = nil
    }
}

@MainActor
private final class ActivationSettingsPersister {
    private var settings: TimerSettings?

    func load() -> TimerSettings? { settings }

    func save(_ value: TimerSettings) { settings = value }
}

extension ActivationSettingsPersister: @MainActor ValuePersisting<TimerSettings> {}
