import Foundation
import OSLog

protocol LiveActivityCancellationWaiting: Sendable {
    nonisolated func wait() async
}

nonisolated struct SystemLiveActivityCancellationWaiter: LiveActivityCancellationWaiting {
    func wait() async {
        try? await Task.sleep(for: .milliseconds(100))
    }
}

actor LiveActivityController {
    private let publisher: any LiveActivityPublishing
    private let cancellationWaiter: any LiveActivityCancellationWaiting
    private let logger = Logger(subsystem: "app.passata.Passata", category: "live-activity")
    private let relay = StateChangeRelay<LiveActivityControllerEvent>()

    init(
        publisher: any LiveActivityPublishing = SystemLiveActivityPublisher(),
        cancellationWaiter: any LiveActivityCancellationWaiting = SystemLiveActivityCancellationWaiter()
    ) {
        self.publisher = publisher
        self.cancellationWaiter = cancellationWaiter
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
        cycleRules: CycleRules? = nil,
        upcomingBoundaries: [PhaseBoundary] = []
    ) {
        let rules = cycleRules ?? CycleRules(
            sessionsPerCycle: sessionsPerCycle,
            autoStartBreaks: continuesAutomatically,
            autoStartFocus: continuesAutomatically
        )
        relay.submit(.stateChange(LiveActivitySyncStateChange(
            phase: phase,
            sessionIndex: sessionIndex,
            sessionsPerCycle: sessionsPerCycle,
            render: render,
            kind: kind,
            continuesAutomatically: continuesAutomatically,
            cycleRules: rules,
            upcomingBoundaries: upcomingBoundaries
        )))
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
        relay.submit(.launchReconciliation(
            LiveActivityLaunchState(
                phase: phase,
                sessionIndex: sessionIndex,
                sessionsPerCycle: sessionsPerCycle,
                render: render,
                cycleRules: rules,
                upcomingBoundaries: upcomingBoundaries
            ),
            nil
        ))
    }

    func flush() async {
        await withCheckedContinuation { continuation in
            relay.submit(.flush(continuation))
        }
    }

    func reconcileOnLaunch(
        phase: Phase,
        sessionIndex: Int,
        sessionsPerCycle: Int,
        status: RunStatus,
        render: RenderState,
        cycleRules: CycleRules? = nil,
        upcomingBoundaries: [PhaseBoundary] = []
    ) async {
        let launch = LiveActivityLaunchState(
            phase: phase,
            sessionIndex: sessionIndex,
            sessionsPerCycle: sessionsPerCycle,
            render: render,
            cycleRules: cycleRules ?? CycleRules(sessionsPerCycle: sessionsPerCycle),
            upcomingBoundaries: upcomingBoundaries
        )
        await withCheckedContinuation { continuation in
            relay.submit(.launchReconciliation(launch, continuation))
        }
    }

    private func handle(_ event: LiveActivitySyncStateChange) async {
        if case .completed = event.kind, event.continuesAutomatically { return }
        await reconcile(
            phase: event.phase,
            sessionIndex: event.sessionIndex,
            sessionsPerCycle: event.sessionsPerCycle,
            render: event.render,
            cycleRules: event.cycleRules,
            upcomingBoundaries: event.upcomingBoundaries,
            mayCreateVisibleCard: event.mayCreateVisibleCard
        )
    }

    private func reconcileOnLaunch(_ launch: LiveActivityLaunchState) async {
        await reconcile(
            phase: launch.phase,
            sessionIndex: launch.sessionIndex,
            sessionsPerCycle: launch.sessionsPerCycle,
            render: launch.render,
            cycleRules: launch.cycleRules,
            upcomingBoundaries: launch.upcomingBoundaries,
            mayCreateVisibleCard: false
        )
    }

    private func reconcile(
        phase: Phase,
        sessionIndex: Int,
        sessionsPerCycle: Int,
        render: RenderState,
        cycleRules: CycleRules,
        upcomingBoundaries: [PhaseBoundary],
        mayCreateVisibleCard: Bool
    ) async {
        let activities = await publisher.activities()
        var currentActivities = activities
        log(activities: activities, context: "observed")
        var plan = makePlan(
            phase: phase,
            sessionIndex: sessionIndex,
            sessionsPerCycle: sessionsPerCycle,
            render: render,
            cycleRules: cycleRules,
            upcomingBoundaries: upcomingBoundaries,
            activities: activities
        )
        log(plan: plan, phase: phase, sessionIndex: sessionIndex)

        if !plan.bookedCardsToCancel.isEmpty {
            await cancelBookedCards(plan.bookedCardsToCancel, from: activities)
            currentActivities = await waitForCancelledCardsToDisappear(plan.bookedCardsToCancel)
            plan = makePlan(
                phase: phase,
                sessionIndex: sessionIndex,
                sessionsPerCycle: sessionsPerCycle,
                render: render,
                cycleRules: cycleRules,
                upcomingBoundaries: upcomingBoundaries,
                activities: currentActivities
            )
        }

        guard let currentCard = plan.currentCard else {
            await endActivities(plan.activeCardsToEnd, from: currentActivities)
            return
        }

        let visibleCardIsReady: Bool
        if let visibleActivityID = plan.visibleActivityID {
            visibleCardIsReady = await publisher.update(activityID: visibleActivityID, card: currentCard)
            if visibleCardIsReady {
                log(action: "updated visible", card: currentCard)
            }
        } else {
            visibleCardIsReady = mayCreateVisibleCard && request(currentCard)
        }

        guard visibleCardIsReady else { return }
        await endActivities(plan.activeCardsToEnd, from: currentActivities)
        for futureCard in plan.futureCardsToBook {
            _ = request(futureCard)
        }
    }

    private func makePlan(
        phase: Phase,
        sessionIndex: Int,
        sessionsPerCycle: Int,
        render: RenderState,
        cycleRules: CycleRules,
        upcomingBoundaries: [PhaseBoundary],
        activities: [LiveActivityActivitySnapshot]
    ) -> LiveActivityReconciliationPlan {
        LiveActivityPlanner.plan(
            phase: phase,
            sessionIndex: sessionIndex,
            sessionsPerCycle: sessionsPerCycle,
            render: render,
            cycleRules: cycleRules,
            upcomingBoundaries: upcomingBoundaries,
            activities: activities,
            now: .now
        )
    }

    private func cancelBookedCards(_ identifiers: [String], from activities: [LiveActivityActivitySnapshot]) async {
        for identifier in identifiers {
            guard let activity = activities.first(where: { $0.id == identifier }) else { continue }
            log(action: "cancel booked", card: activity.card)
            await publisher.end(activityID: identifier)
        }
    }

    private func waitForCancelledCardsToDisappear(
        _ identifiers: [String]
    ) async -> [LiveActivityActivitySnapshot] {
        var activities = await publisher.activities()
        for _ in 0..<20 where identifiers.contains(where: { identifier in activities.contains(where: { $0.id == identifier }) }) {
            await cancellationWaiter.wait()
            activities = await publisher.activities()
        }
        let stillPending = identifiers.filter { identifier in
            activities.contains(where: { $0.id == identifier })
        }
        if !stillPending.isEmpty {
            await cancelBookedCards(stillPending, from: activities)
            activities = await publisher.activities()
        }
        return activities
    }

    private func endActivities(_ identifiers: [String], from activities: [LiveActivityActivitySnapshot]) async {
        for identifier in identifiers {
            guard let activity = activities.first(where: { $0.id == identifier }) else { continue }
            log(action: "end obsolete", card: activity.card)
            await publisher.end(activityID: identifier)
        }
    }

    @discardableResult
    private func request(_ card: LiveActivityCardPlan) -> Bool {
        do {
            _ = try publisher.request(card)
            log(action: "requested", card: card)
            return true
        } catch {
            logger.error("activity request refused code=\((error as NSError).code, privacy: .public)")
            return false
        }
    }

    private func log(activities: [LiveActivityActivitySnapshot], context: String) {
        logger.info("activity \(context, privacy: .public) count=\(activities.count, privacy: .public)")
        for activity in activities {
            logger.info(
                "activity state=\(String(describing: activity.lifecycle), privacy: .public) phase=\(activity.card.phase.rawValue, privacy: .public) session=\(activity.card.sessionIndex, privacy: .public) start=\(activity.card.relevanceDate, privacy: .public) end=\(activity.card.staleDate ?? activity.card.relevanceDate, privacy: .public)"
            )
        }
    }

    private func log(plan: LiveActivityReconciliationPlan, phase: Phase, sessionIndex: Int) {
        logger.info(
            "activity plan phase=\(phase.rawValue, privacy: .public) session=\(sessionIndex, privacy: .public) cancelBooked=\(plan.bookedCardsToCancel.count, privacy: .public) endActive=\(plan.activeCardsToEnd.count, privacy: .public) book=\(plan.futureCardsToBook.count, privacy: .public)"
        )
    }

    private func log(action: String, card: LiveActivityCardPlan) {
        logger.info(
            "activity \(action, privacy: .public) phase=\(card.phase.rawValue, privacy: .public) session=\(card.sessionIndex, privacy: .public) start=\(card.relevanceDate, privacy: .public) end=\(card.staleDate ?? card.relevanceDate, privacy: .public)"
        )
    }
}

nonisolated private struct LiveActivitySyncStateChange: Sendable {
    let phase: Phase
    let sessionIndex: Int
    let sessionsPerCycle: Int
    let render: RenderState
    let kind: TimerEngine.TransitionKind
    let continuesAutomatically: Bool
    let cycleRules: CycleRules
    let upcomingBoundaries: [PhaseBoundary]

    var mayCreateVisibleCard: Bool {
        switch kind {
        case .started, .startedNext, .reconciled: true
        case .resumed, .paused, .completed, .skipped, .reset, .reanchored: false
        }
    }
}

nonisolated private struct LiveActivityLaunchState: Sendable {
    let phase: Phase
    let sessionIndex: Int
    let sessionsPerCycle: Int
    let render: RenderState
    let cycleRules: CycleRules
    let upcomingBoundaries: [PhaseBoundary]
}

nonisolated private enum LiveActivityControllerEvent: Sendable {
    case stateChange(LiveActivitySyncStateChange)
    case launchReconciliation(LiveActivityLaunchState, CheckedContinuation<Void, Never>?)
    case flush(CheckedContinuation<Void, Never>)
}
