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
            upcomingBoundaries: upcomingBoundaries,
            cycleRules: cycleRules ?? CycleRules(
                sessionsPerCycle: sessionsPerCycle,
                autoStartBreaks: continuesAutomatically,
                autoStartFocus: continuesAutomatically
            ),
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
        switch event.stateChange.kind {
        case .started, .resumed, .startedNext:
            guard case .running = event.stateChange.render else { return }
            latestRunningSchedule = (event.upcomingBoundaries, event.cycleRules)
            await notifier.scheduleChain(
                event.upcomingBoundaries,
                cycleRules: event.cycleRules,
                choices: event.notificationChoices
            )
        case .reanchored, .reconciled:
            guard case .running = event.stateChange.render else {
                latestRunningSchedule = nil
                await notifier.cancelPending()
                return
            }
            latestRunningSchedule = (event.upcomingBoundaries, event.cycleRules)
            await notifier.scheduleChain(
                event.upcomingBoundaries,
                cycleRules: event.cycleRules,
                choices: event.notificationChoices
            )
        case .completed where event.stateChange.continuesAutomatically:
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
    let stateChange: StateChangeEvent
    let upcomingBoundaries: [PhaseBoundary]
    let cycleRules: CycleRules
    let notificationChoices: PhaseNotificationChoices
}

nonisolated private enum PhaseCompletionControllerEvent: Sendable {
    case stateChange(PhaseCompletionEvent)
    case choicesChanged(PhaseNotificationChoices)
    case flush(CheckedContinuation<Void, Never>)
}
