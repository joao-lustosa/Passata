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
    private var launchVisibleCardRequestWasRefused = false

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
                upcomingBoundaries: upcomingBoundaries,
                mayCreateVisibleCard: true,
                mayBookMissingCards: false,
                isInitialLaunch: true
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
        status _: RunStatus,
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
            upcomingBoundaries: upcomingBoundaries,
            mayCreateVisibleCard: true,
            mayBookMissingCards: false,
            isInitialLaunch: true
        )
        await withCheckedContinuation { continuation in
            relay.submit(.launchReconciliation(launch, continuation))
        }
    }

    func reconcileForBackgroundRefresh(
        phase: Phase,
        sessionIndex: Int,
        sessionsPerCycle: Int,
        render: RenderState,
        cycleRules: CycleRules,
        upcomingBoundaries: [PhaseBoundary]
    ) async {
        let refresh = LiveActivityLaunchState(
            phase: phase,
            sessionIndex: sessionIndex,
            sessionsPerCycle: sessionsPerCycle,
            render: render,
            cycleRules: cycleRules,
            upcomingBoundaries: upcomingBoundaries,
            mayCreateVisibleCard: false,
            mayBookMissingCards: false,
            isInitialLaunch: false
        )
        await withCheckedContinuation { continuation in
            relay.submit(.launchReconciliation(refresh, continuation))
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
            mayCreateVisibleCard: event.mayCreateVisibleCard,
            mayBookMissingCards: event.mayBookMissingCards,
            isInitialLaunch: false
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
            mayCreateVisibleCard: launch.mayCreateVisibleCard,
            mayBookMissingCards: launch.mayBookMissingCards,
            isInitialLaunch: launch.isInitialLaunch
        )
    }

    func reconcileWhenAppBecomesActive(
        phase: Phase,
        sessionIndex: Int,
        sessionsPerCycle: Int,
        render: RenderState,
        cycleRules: CycleRules,
        upcomingBoundaries: [PhaseBoundary]
    ) async {
        logger.info("activity app became active")
        let activeState = LiveActivityLaunchState(
            phase: phase,
            sessionIndex: sessionIndex,
            sessionsPerCycle: sessionsPerCycle,
            render: render,
            cycleRules: cycleRules,
            upcomingBoundaries: upcomingBoundaries,
            mayCreateVisibleCard: launchVisibleCardRequestWasRefused,
            mayBookMissingCards: true,
            isInitialLaunch: false
        )
        await withCheckedContinuation { continuation in
            relay.submit(.launchReconciliation(activeState, continuation))
        }
    }

    private func reconcile(
        phase: Phase,
        sessionIndex: Int,
        sessionsPerCycle: Int,
        render: RenderState,
        cycleRules: CycleRules,
        upcomingBoundaries: [PhaseBoundary],
        mayCreateVisibleCard: Bool,
        mayBookMissingCards: Bool,
        isInitialLaunch: Bool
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
            activities: activities,
            mayBookMissingCards: mayBookMissingCards
        )
        log(plan: plan, phase: phase, sessionIndex: sessionIndex)

        var readyVisibleActivityID: String?
        if plan.pendingCurrentActivityID == nil,
           let currentCard = plan.currentCard,
           let visibleActivityID = plan.visibleActivityID {
            if visibleActivityIsInSync(
                activityID: visibleActivityID,
                card: currentCard,
                activities: currentActivities
            ) {
                readyVisibleActivityID = visibleActivityID
                launchVisibleCardRequestWasRefused = false
            } else if await publisher.update(activityID: visibleActivityID, card: currentCard, alertPhase: nil) {
                readyVisibleActivityID = visibleActivityID
                launchVisibleCardRequestWasRefused = false
                log(action: "updated visible", card: currentCard)
            } else if isInitialLaunch {
                launchVisibleCardRequestWasRefused = true
            }
        }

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
                activities: currentActivities,
                mayBookMissingCards: mayBookMissingCards
            )
        }

        if let pendingCurrentActivityID = plan.pendingCurrentActivityID {
            currentActivities = await waitForCurrentCardToStart(pendingCurrentActivityID, currentActivities)
            plan = makePlan(
                phase: phase,
                sessionIndex: sessionIndex,
                sessionsPerCycle: sessionsPerCycle,
                render: render,
                cycleRules: cycleRules,
                upcomingBoundaries: upcomingBoundaries,
                activities: currentActivities,
                mayBookMissingCards: mayBookMissingCards
            )
        }

        for update in plan.bookedCardsToUpdate {
            if await updateBookedCard(update, among: currentActivities) {
                log(action: "updated booked", card: update.card)
            }
        }

        guard let currentCard = plan.currentCard else {
            if isInitialLaunch { launchVisibleCardRequestWasRefused = false }
            await endActivities(plan.activeCardsToEnd, from: currentActivities)
            return
        }

        let visibleCardIsReady: Bool
        if readyVisibleActivityID == plan.visibleActivityID, readyVisibleActivityID != nil {
            visibleCardIsReady = true
        } else if let visibleActivityID = plan.visibleActivityID {
            if visibleActivityIsInSync(
                activityID: visibleActivityID,
                card: currentCard,
                activities: currentActivities
            ) {
                visibleCardIsReady = true
                launchVisibleCardRequestWasRefused = false
            } else {
                visibleCardIsReady = await publisher.update(
                    activityID: visibleActivityID,
                    card: currentCard,
                    alertPhase: nil
                )
            }
            if visibleCardIsReady {
                launchVisibleCardRequestWasRefused = false
                if readyVisibleActivityID != visibleActivityID {
                    log(action: "updated visible", card: currentCard)
                }
            } else if isInitialLaunch {
                launchVisibleCardRequestWasRefused = true
            }
        } else {
            if mayCreateVisibleCard {
                visibleCardIsReady = await request(currentCard) == nil
                if visibleCardIsReady {
                    launchVisibleCardRequestWasRefused = false
                } else if isInitialLaunch {
                    launchVisibleCardRequestWasRefused = true
                }
            } else {
                visibleCardIsReady = false
                if isInitialLaunch { launchVisibleCardRequestWasRefused = false }
            }
        }

        guard visibleCardIsReady else { return }
        await endActivities(plan.activeCardsToEnd, from: currentActivities)
        guard mayBookMissingCards else { return }
        for futureCard in plan.futureCardsToBook {
            guard let refusal = await request(futureCard) else { continue }
            logger.error("activity booking stopped after refusal code=\((refusal as NSError).code, privacy: .public)")
            if refusal is LiveActivityBookingRefusal {
                await recoverAfterCapacityRefusal(
                    phase: phase,
                    sessionIndex: sessionIndex,
                    sessionsPerCycle: sessionsPerCycle,
                    render: render,
                    cycleRules: cycleRules,
                    upcomingBoundaries: upcomingBoundaries
                )
            } else {
                await reconcileWithoutBooking(
                    phase: phase,
                    sessionIndex: sessionIndex,
                    sessionsPerCycle: sessionsPerCycle,
                    render: render,
                    cycleRules: cycleRules,
                    upcomingBoundaries: upcomingBoundaries
                )
            }
            break
        }
    }

    private func reconcileWithoutBooking(
        phase: Phase,
        sessionIndex: Int,
        sessionsPerCycle: Int,
        render: RenderState,
        cycleRules: CycleRules,
        upcomingBoundaries: [PhaseBoundary]
    ) async {
        await reconcile(
            phase: phase,
            sessionIndex: sessionIndex,
            sessionsPerCycle: sessionsPerCycle,
            render: render,
            cycleRules: cycleRules,
            upcomingBoundaries: upcomingBoundaries,
            mayCreateVisibleCard: false,
            mayBookMissingCards: false,
            isInitialLaunch: false
        )
    }

    private func visibleActivityIsInSync(
        activityID: String,
        card: LiveActivityCardPlan,
        activities: [LiveActivityActivitySnapshot]
    ) -> Bool {
        activities.first(where: { $0.id == activityID })?.card.matches(card) == true
    }

    private func updateBookedCard(
        _ update: LiveActivityCardUpdate,
        among activities: [LiveActivityActivitySnapshot]
    ) async -> Bool {
        let activity = activities.first(where: { $0.id == update.activityID })
        let alertPhase = activity?.lifecycle == .pending
            ? update.card.alertPhase ?? update.card.phase
            : nil
        return await publisher.update(
            activityID: update.activityID,
            card: update.card,
            alertPhase: alertPhase
        )
    }

    private func makePlan(
        phase: Phase,
        sessionIndex: Int,
        sessionsPerCycle: Int,
        render: RenderState,
        cycleRules: CycleRules,
        upcomingBoundaries: [PhaseBoundary],
        activities: [LiveActivityActivitySnapshot],
        mayBookMissingCards: Bool = true,
        maximumBookedCards: Int = LiveActivityPlanner.maximumBookedCards
    ) -> LiveActivityReconciliationPlan {
        LiveActivityPlanner.plan(
            phase: phase,
            sessionIndex: sessionIndex,
            sessionsPerCycle: sessionsPerCycle,
            render: render,
            cycleRules: cycleRules,
            upcomingBoundaries: upcomingBoundaries,
            activities: activities,
            now: .now,
            mayBookMissingCards: mayBookMissingCards,
            maximumBookedCards: maximumBookedCards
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

    private func waitForCurrentCardToStart(
        _ identifier: String,
        _ initialActivities: [LiveActivityActivitySnapshot]
    ) async -> [LiveActivityActivitySnapshot] {
        var activities = initialActivities
        for _ in 0..<20 {
            guard let current = activities.first(where: { $0.id == identifier }) else { return activities }
            guard current.lifecycle == .pending else { return activities }
            await cancellationWaiter.wait()
            activities = await publisher.activities()
        }

        guard activities.contains(where: { $0.id == identifier && $0.lifecycle == .pending }) else {
            return activities
        }
        if let pending = activities.first(where: { $0.id == identifier }) {
            log(action: "cancel pending card that did not start", card: pending.card)
            await publisher.end(activityID: identifier)
        }
        return await waitForCancelledCardsToDisappear([identifier])
    }

    private func endActivities(_ identifiers: [String], from activities: [LiveActivityActivitySnapshot]) async {
        for identifier in identifiers {
            guard let activity = activities.first(where: { $0.id == identifier }) else { continue }
            log(action: "end obsolete", card: activity.card)
            await publisher.end(activityID: identifier)
        }
    }

    private func request(_ card: LiveActivityCardPlan) async -> Error? {
        do {
            _ = try publisher.request(card)
            log(action: card.relevanceDate > .now ? "booked" : "requested", card: card)
            return nil
        } catch {
            logger.error("activity request refused code=\((error as NSError).code, privacy: .public)")
            return error
        }
    }

    private func recoverAfterCapacityRefusal(
        phase: Phase,
        sessionIndex: Int,
        sessionsPerCycle: Int,
        render: RenderState,
        cycleRules: CycleRules,
        upcomingBoundaries: [PhaseBoundary]
    ) async {
        var activities = await publisher.activities()
        var maximumBookedCards = bookedFutureCardCount(
            in: activities,
            sessionsPerCycle: sessionsPerCycle,
            upcomingBoundaries: upcomingBoundaries
        )

        for _ in 0...LiveActivityPlanner.maximumBookedCards {
            let plan = makePlan(
                phase: phase,
                sessionIndex: sessionIndex,
                sessionsPerCycle: sessionsPerCycle,
                render: render,
                cycleRules: cycleRules,
                upcomingBoundaries: upcomingBoundaries,
                activities: activities,
                maximumBookedCards: maximumBookedCards
            )

            if let currentCard = plan.currentCard,
               let visibleActivityID = plan.visibleActivityID,
               !visibleActivityIsInSync(
                   activityID: visibleActivityID,
                   card: currentCard,
                   activities: activities
               ),
               await publisher.update(activityID: visibleActivityID, card: currentCard, alertPhase: nil) {
                log(action: "updated visible after capacity refusal", card: currentCard)
            }
            for update in plan.bookedCardsToUpdate {
                if await updateBookedCard(update, among: activities) {
                    log(action: "updated booked after capacity refusal", card: update.card)
                }
            }

            if !plan.bookedCardsToCancel.isEmpty {
                await cancelBookedCards(plan.bookedCardsToCancel, from: activities)
                activities = await waitForCancelledCardsToDisappear(plan.bookedCardsToCancel)
            }

            var capacityWasRefusedAgain = false
            for futureCard in plan.futureCardsToBook {
                guard let refusal = await request(futureCard) else { continue }
                guard refusal is LiveActivityBookingRefusal else {
                    await reconcileWithoutBooking(
                        phase: phase,
                        sessionIndex: sessionIndex,
                        sessionsPerCycle: sessionsPerCycle,
                        render: render,
                        cycleRules: cycleRules,
                        upcomingBoundaries: upcomingBoundaries
                    )
                    return
                }
                activities = await publisher.activities()
                let reducedCapacity = bookedFutureCardCount(
                    in: activities,
                    sessionsPerCycle: sessionsPerCycle,
                    upcomingBoundaries: upcomingBoundaries
                )
                guard reducedCapacity < maximumBookedCards else { return }
                maximumBookedCards = reducedCapacity
                capacityWasRefusedAgain = true
                break
            }
            guard capacityWasRefusedAgain else { return }
        }
    }

    private func bookedFutureCardCount(
        in activities: [LiveActivityActivitySnapshot],
        sessionsPerCycle: Int,
        upcomingBoundaries: [PhaseBoundary]
    ) -> Int {
        guard upcomingBoundaries.count > 1 else { return 0 }
        return min(
            LiveActivityPlanner.maximumBookedCards,
            (1..<upcomingBoundaries.count).reduce(into: 0) { count, index in
                let boundary = upcomingBoundaries[index]
                let expected = LiveActivityCardPlan(
                    phase: boundary.phase,
                    sessionIndex: boundary.sessionIndex,
                    sessionsPerCycle: sessionsPerCycle,
                    render: .running(
                        phaseStart: upcomingBoundaries[index - 1].phaseEnd,
                        phaseEnd: boundary.phaseEnd
                    ),
                    followUp: nil,
                    relevanceDate: upcomingBoundaries[index - 1].phaseEnd
                )
                if activities.contains(where: { $0.card.matchesOccurrence(of: expected) }) {
                    count += 1
                }
            }
        )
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

    var mayBookMissingCards: Bool {
        switch kind {
        case .started, .resumed, .startedNext, .reconciled, .reanchored: true
        case .paused, .completed, .skipped, .reset: false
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
    let mayCreateVisibleCard: Bool
    let mayBookMissingCards: Bool
    let isInitialLaunch: Bool
}

nonisolated private enum LiveActivityControllerEvent: Sendable {
    case stateChange(LiveActivitySyncStateChange)
    case launchReconciliation(LiveActivityLaunchState, CheckedContinuation<Void, Never>?)
    case flush(CheckedContinuation<Void, Never>)
}
