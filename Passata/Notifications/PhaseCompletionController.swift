import Foundation

actor PhaseCompletionController {
    private let notifier: any PhaseCompletionNotifying
    private let relay = StateChangeRelay<PhaseCompletionControllerEvent>()
    private var latestRunningSchedule: (boundaries: [PhaseBoundary], cycleRules: CycleRules)?

    init(notifier: any PhaseCompletionNotifying = SystemPhaseCompletionNotifier()) {
        self.notifier = notifier
        let relay = relay
        Task { [weak self] in
            for await event in relay.events {
                guard let self else { return }
                switch event {
                case .stateChange(let stateChange):
                    await self.handle(stateChange)
                case .choicesChanged(let choices):
                    await self.applyNotificationChoices(choices)
                case .flush(let completion):
                    completion.resume()
                }
            }
        }
    }

    nonisolated func submit(
        state: TimerSyncState,
        kind: TimerEngine.TransitionKind,
        notificationChoices: PhaseNotificationChoices = PhaseNotificationChoices()
    ) {
        relay.submit(.stateChange(PhaseCompletionEvent(
            state: state,
            kind: kind,
            notificationChoices: notificationChoices
        )))
    }

    nonisolated func updateNotificationChoices(_ choices: PhaseNotificationChoices) {
        relay.submit(.choicesChanged(choices))
    }

    func flush() async {
        await withCheckedContinuation { continuation in
            relay.submit(.flush(continuation))
        }
    }

    private func handle(_ event: PhaseCompletionEvent) async {
        switch event.kind {
        case .started, .resumed, .startedNext:
            guard case .running = event.state.render else { return }
            latestRunningSchedule = (event.state.upcomingBoundaries, event.state.cycleRules)
            await notifier.scheduleChain(
                event.state.upcomingBoundaries,
                cycleRules: event.state.cycleRules,
                choices: event.notificationChoices
            )
        case .reanchored, .reconciled:
            guard case .running = event.state.render else {
                latestRunningSchedule = nil
                await notifier.cancelPending()
                return
            }
            latestRunningSchedule = (event.state.upcomingBoundaries, event.state.cycleRules)
            await notifier.scheduleChain(
                event.state.upcomingBoundaries,
                cycleRules: event.state.cycleRules,
                choices: event.notificationChoices
            )
        case .completed where event.state.continuesAutomatically:
            break
        case .paused, .reset, .skipped, .completed:
            latestRunningSchedule = nil
            await notifier.cancelPending()
        }
    }

    private func applyNotificationChoices(_ choices: PhaseNotificationChoices) async {
        guard let latestRunningSchedule else { return }
        await notifier.scheduleChain(
            latestRunningSchedule.boundaries,
            cycleRules: latestRunningSchedule.cycleRules,
            choices: choices
        )
    }
}

nonisolated private struct PhaseCompletionEvent: Sendable {
    let state: TimerSyncState
    let kind: TimerEngine.TransitionKind
    let notificationChoices: PhaseNotificationChoices
}

nonisolated private enum PhaseCompletionControllerEvent: Sendable {
    case stateChange(PhaseCompletionEvent)
    case choicesChanged(PhaseNotificationChoices)
    case flush(CheckedContinuation<Void, Never>)
}
