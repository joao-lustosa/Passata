#if os(iOS)
import BackgroundTasks
import Foundation

@MainActor
enum BackgroundRefreshScheduler {
    nonisolated static let identifier = "app.passata.Passata.refresh"

    static func schedule(
        for engine: TimerEngine,
        now: Date = .now,
        taskScheduler: any BackgroundRefreshTaskScheduling = SystemBackgroundRefreshTaskScheduling()
    ) {
        taskScheduler.cancel(taskRequestWithIdentifier: identifier)
        let earliestBeginDate: Date
        switch engine.status {
        case .running:
            guard case .running(_, let phaseEnd) = engine.currentRenderState else { return }
            earliestBeginDate = phaseEnd
        case .complete where engine.cycleRules.continuesAutomatically(
            after: engine.phase,
            sessionIndex: engine.sessionIndex
        ):
            earliestBeginDate = now.addingTimeInterval(3)
        case .idle, .paused, .complete:
            return
        }

        do {
            try taskScheduler.submit(
                taskRequestWithIdentifier: identifier,
                earliestBeginDate: earliestBeginDate
            )
        } catch {
            // Background refresh is best effort; end-date reconciliation remains authoritative.
        }
    }

    static func reconcile(
        _ engine: TimerEngine,
        now: Date = .now,
        taskScheduler: any BackgroundRefreshTaskScheduling = SystemBackgroundRefreshTaskScheduling()
    ) {
        engine.refresh()
        schedule(for: engine, now: now, taskScheduler: taskScheduler)
    }
}

@MainActor
protocol BackgroundRefreshTaskScheduling {
    func cancel(taskRequestWithIdentifier identifier: String)
    func submit(taskRequestWithIdentifier identifier: String, earliestBeginDate: Date) throws
}

@MainActor
private struct SystemBackgroundRefreshTaskScheduling: BackgroundRefreshTaskScheduling {
    func cancel(taskRequestWithIdentifier identifier: String) {
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: identifier)
    }

    func submit(taskRequestWithIdentifier identifier: String, earliestBeginDate: Date) throws {
        let request = BGAppRefreshTaskRequest(identifier: identifier)
        request.earliestBeginDate = earliestBeginDate
        try BGTaskScheduler.shared.submit(request)
    }
}
#endif
