import Foundation

actor LiveActivityController {
    private let publisher: any LiveActivityPublishing
    private let relay = StateChangeRelay<LiveActivityControllerEvent>()

    init(publisher: any LiveActivityPublishing = SystemLiveActivityPublisher()) {
        self.publisher = publisher
        let relay = relay
        Task { [weak self] in
            for await event in relay.events {
                guard let self else { return }
                switch event {
                case .stateChange(let stateChange):
                    await self.handle(stateChange)
                case .launchReconciliation(let launch, let completion):
                    await self.reconcileOnLaunch(launch)
                    completion?.resume()
                case .flush(let completion):
                    completion.resume()
                }
            }
        }
    }

    nonisolated func submit(
        phase: Phase,
        sessionIndex: Int,
        sessionsPerCycle: Int,
        render: RenderState,
        kind: TimerEngine.TransitionKind,
        continuesAutomatically: Bool,
        theme: ColourTheme? = nil
    ) {
        relay.submit(.stateChange(StateChangeEvent(
            phase: phase,
            sessionIndex: sessionIndex,
            sessionsPerCycle: sessionsPerCycle,
            render: render,
            kind: kind,
            continuesAutomatically: continuesAutomatically,
            theme: theme
        )))
    }

    nonisolated func submitLaunchReconciliation(
        phase: Phase,
        sessionIndex: Int,
        sessionsPerCycle: Int,
        status: RunStatus,
        render: RenderState,
        theme: ColourTheme? = nil
    ) {
        relay.submit(.launchReconciliation(
            LiveActivityLaunchState(
                phase: phase,
                sessionIndex: sessionIndex,
                sessionsPerCycle: sessionsPerCycle,
                status: status,
                render: render,
                theme: theme
            ),
            nil
        ))
    }

    func flush() async {
        await withCheckedContinuation { continuation in
            relay.submit(.flush(continuation))
        }
    }

    private func handle(_ event: StateChangeEvent) async {
        let content = PassataActivityAttributes.ContentState(
            phase: event.phase,
            sessionIndex: event.sessionIndex,
            sessionsPerCycle: event.sessionsPerCycle,
            render: event.render,
            theme: event.theme
        )
        let staleDate: Date? = {
            if case .running(_, let phaseEnd) = event.render { return phaseEnd }
            return nil
        }()

        switch event.kind {
        case .started, .startedNext:
            await reconcileActiveActivity(content, staleDate: staleDate, status: .running)
        case .resumed, .paused, .reanchored:
            await publisher.update(content, staleDate: staleDate)
        case .completed where !event.continuesAutomatically, .skipped, .reset:
            await publisher.endImmediately(content)
        case .completed:
            await publisher.update(content, staleDate: staleDate)
        case .reconciled:
            let status: RunStatus = if case .running = event.render { .running } else { .complete }
            await reconcileActiveActivity(content, staleDate: staleDate, status: status)
        }
    }

    func reconcileOnLaunch(
        phase: Phase,
        sessionIndex: Int,
        sessionsPerCycle: Int,
        status: RunStatus,
        render: RenderState,
        theme: ColourTheme? = nil
    ) async {
        let launch = LiveActivityLaunchState(
            phase: phase,
            sessionIndex: sessionIndex,
            sessionsPerCycle: sessionsPerCycle,
            status: status,
            render: render,
            theme: theme
        )
        await withCheckedContinuation { continuation in
            relay.submit(.launchReconciliation(launch, continuation))
        }
    }

    private func reconcileOnLaunch(_ launch: LiveActivityLaunchState) async {
        let exists = await publisher.hasActiveActivity()
        let content = PassataActivityAttributes.ContentState(
            phase: launch.phase,
            sessionIndex: launch.sessionIndex,
            sessionsPerCycle: launch.sessionsPerCycle,
            render: launch.render,
            theme: launch.theme
        )
        let staleDate: Date? = {
            if case .running(_, let phaseEnd) = launch.render { return phaseEnd }
            return nil
        }()

        await reconcileActiveActivity(content, staleDate: staleDate, status: launch.status, exists: exists)
    }

    private func reconcileActiveActivity(
        _ content: PassataActivityAttributes.ContentState,
        staleDate: Date?,
        status: RunStatus,
        exists knownActivityState: Bool? = nil
    ) async {
        let exists: Bool
        if let knownActivityState {
            exists = knownActivityState
        } else {
            exists = await publisher.hasActiveActivity()
        }

        switch status {
        case .idle, .complete:
            if exists { await publisher.endImmediately(content) }
        case .running, .paused:
            if exists {
                await publisher.update(content, staleDate: staleDate)
            } else {
                do {
                    try publisher.request(content, staleDate: staleDate)
                } catch {
                    // Live Activities may be disabled or unauthorized; the timer remains unaffected.
                }
            }
        }
    }
}

nonisolated private struct LiveActivityLaunchState: Sendable {
    let phase: Phase
    let sessionIndex: Int
    let sessionsPerCycle: Int
    let status: RunStatus
    let render: RenderState
    let theme: ColourTheme?
}

nonisolated private enum LiveActivityControllerEvent: Sendable {
    case stateChange(StateChangeEvent)
    case launchReconciliation(LiveActivityLaunchState, CheckedContinuation<Void, Never>?)
    case flush(CheckedContinuation<Void, Never>)
}
