import Foundation

actor PhaseCompletionController {
    private let notifier: any PhaseCompletionNotifying
    private let relay = StateChangeRelay<PhaseCompletionControllerEvent>()

    init(notifier: any PhaseCompletionNotifying = SystemPhaseCompletionNotifier()) {
        self.notifier = notifier
        let relay = relay
        Task { [weak self] in
            for await event in relay.events {
                guard let self else { return }
                switch event {
                case .stateChange(let stateChange):
                    await self.handle(stateChange)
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
        upcomingBoundaries: [PhaseBoundary]
    ) {
        let stateChange = StateChangeEvent(
            phase: phase,
            sessionIndex: sessionIndex,
            sessionsPerCycle: sessionsPerCycle,
            render: render,
            kind: kind,
            continuesAutomatically: continuesAutomatically
        )
        relay.submit(.stateChange(PhaseCompletionEvent(
            stateChange: stateChange,
            upcomingBoundaries: upcomingBoundaries
        )))
    }

    func flush() async {
        await withCheckedContinuation { continuation in
            relay.submit(.flush(continuation))
        }
    }

    private func handle(_ event: PhaseCompletionEvent) async {
        switch event.stateChange.kind {
        case .started, .resumed, .startedNext:
            guard case .running = event.stateChange.render else { return }
            await notifier.scheduleChain(event.upcomingBoundaries)
        case .reanchored, .reconciled:
            guard case .running = event.stateChange.render else {
                await notifier.cancelPending()
                return
            }
            await notifier.scheduleChain(event.upcomingBoundaries)
        case .completed where event.stateChange.continuesAutomatically:
            break
        case .paused, .reset, .skipped, .completed:
            await notifier.cancelPending()
        }
    }
}

nonisolated private struct PhaseCompletionEvent: Sendable {
    let stateChange: StateChangeEvent
    let upcomingBoundaries: [PhaseBoundary]
}

nonisolated private enum PhaseCompletionControllerEvent: Sendable {
    case stateChange(PhaseCompletionEvent)
    case flush(CheckedContinuation<Void, Never>)
}
