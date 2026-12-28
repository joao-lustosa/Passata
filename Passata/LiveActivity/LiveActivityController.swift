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
    // Planner count excludes the visible card, so three future cards seed four paired cards total.
    private static let pairedStartFutureCardLimit = 3

    private enum ActivityFollowUpCondition: Equatable {
        case activeOrGone
        case gone
    }

    private let publisher: any LiveActivityPublishing
    private let cancellationWaiter: any LiveActivityCancellationWaiting
    private let logger = Logger(subsystem: "app.passata.Passata", category: "live-activity")
    private let relay = StateChangeRelay<LiveActivityControllerEvent>()
    private var launchVisibleCardRequestWasRefused = false
    private var pairedCoverageCapacityRefusal: LiveActivityPhaseKey?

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
                case .reconcile(let reconciliation, let completion):
                    await self.reconcile(reconciliation)
                    completion?.resume()
                case .flush(let completion):
                    completion.resume()
                }
            }
        }
    }

    nonisolated func submit(state: TimerSyncState, kind: TimerEngine.TransitionKind) {
        relay.submit(.reconcile(LiveActivityReconciliationRequest(
            state: state,
            policy: .transition(kind)
        ), nil))
    }

    nonisolated func submitLaunchReconciliation(
        state: TimerSyncState
    ) {
        relay.submit(.reconcile(LiveActivityReconciliationRequest(state: state, policy: .launch), nil))
    }

    func flush() async {
        await withCheckedContinuation { continuation in
            relay.submit(.flush(continuation))
        }
    }

    func reconcileForBackgroundRefresh(
        state: TimerSyncState
    ) async {
        await withCheckedContinuation { continuation in
            relay.submit(.reconcile(LiveActivityReconciliationRequest(
                state: state,
                policy: .backgroundRefresh
            ), continuation))
        }
    }

    func reconcileWhenAppBecomesActive(
        state: TimerSyncState
    ) async {
        logger.info("activity app became active")
        await withCheckedContinuation { continuation in
            relay.submit(.reconcile(LiveActivityReconciliationRequest(
                state: state,
                policy: .active(launchVisibleCardRequestWasRefused: launchVisibleCardRequestWasRefused)
            ), continuation))
        }
    }

    private func reconcile(_ reconciliation: LiveActivityReconciliationRequest) async {
        let state = reconciliation.state
        let policy = reconciliation.policy
        if case .backgroundRefresh = policy {
            launchVisibleCardRequestWasRefused = false
        }
        if case .transition(.completed) = policy, state.continuesAutomatically { return }
        let phaseKey = LiveActivityPhaseKey(state: state)
        let pairedCoverageWasRefusedForCurrentPhase = phaseKey != nil
            && pairedCoverageCapacityRefusal == phaseKey
        if !pairedCoverageWasRefusedForCurrentPhase {
            pairedCoverageCapacityRefusal = nil
        }
        let mayCreateVisibleCard = policy.mayCreateVisibleCard
        let mayBookMissingCards = policy.mayBookMissingCards && !pairedCoverageWasRefusedForCurrentPhase
        let isInitialLaunch = policy.isInitialLaunch
        let phase = state.phase
        let sessionIndex = state.sessionIndex
        let activities = await publisher.activities()
        let startsWithPairedCoverage = policy.mayBookMissingCards
            && state.upcomingBoundaries.count > 1
            && !hasUpcomingPhaseCard(in: activities, boundaries: state.upcomingBoundaries)
        let usesPairedCoverage = startsWithPairedCoverage || pairedCoverageWasRefusedForCurrentPhase
        let maximumBookedCards = startsWithPairedCoverage
            ? Self.pairedStartFutureCardLimit
            : pairedCoverageWasRefusedForCurrentPhase
                ? Self.pairedStartFutureCardLimit
                : LiveActivityPlanner.maximumBookedCards
        var currentActivities = activities
        log(activities: activities, context: "observed")
        var plan = makePlan(
            state: state,
            activities: activities,
            mayBookMissingCards: mayBookMissingCards,
            maximumBookedCards: maximumBookedCards
        )
        log(plan: plan, phase: phase, sessionIndex: sessionIndex)

        var readyVisibleActivityID: String?
        if plan.pendingCurrentActivityID == nil,
           let currentCard = plan.currentCard,
           let visibleActivityID = plan.visibleActivityID {
            let visibleCardWasUpdated = await updateVisibleCardIfNeeded(
                activityID: visibleActivityID,
                card: currentCard,
                activities: currentActivities,
                action: "updated visible"
            )
            recordVisibleCardRequestResult(visibleCardWasUpdated, isInitialLaunch: isInitialLaunch)
            if visibleCardWasUpdated {
                readyVisibleActivityID = visibleActivityID
            }
        }

        if !plan.bookedCardsToCancel.isEmpty {
            await endActivities(plan.bookedCardsToCancel, from: activities, action: "cancel booked")
            let activitiesAfterCancellation = await publisher.activities()
            currentActivities = await waitForActivityFollowUp(
                plan.bookedCardsToCancel,
                startingWith: activitiesAfterCancellation,
                until: .gone
            )
            plan = makePlan(
                state: state,
                activities: currentActivities,
                mayBookMissingCards: mayBookMissingCards,
                maximumBookedCards: maximumBookedCards
            )
        }

        if let pendingCurrentActivityID = plan.pendingCurrentActivityID {
            currentActivities = await waitForActivityFollowUp(
                [pendingCurrentActivityID],
                startingWith: currentActivities,
                until: .activeOrGone
            )
            plan = makePlan(
                state: state,
                activities: currentActivities,
                mayBookMissingCards: mayBookMissingCards,
                maximumBookedCards: maximumBookedCards
            )
        }

        for update in plan.bookedCardsToUpdate {
            if await updateBookedCard(update, among: currentActivities) {
                log(action: "updated booked", card: update.card)
            }
        }

        guard let currentCard = plan.currentCard else {
            recordVisibleCardRequestResult(nil, isInitialLaunch: isInitialLaunch)
            await endActivities(plan.activeCardsToEnd, from: currentActivities, action: "end obsolete")
            return
        }

        let visibleCardIsReady: Bool
        if readyVisibleActivityID == plan.visibleActivityID, readyVisibleActivityID != nil {
            visibleCardIsReady = true
        } else if let visibleActivityID = plan.visibleActivityID {
            visibleCardIsReady = await updateVisibleCardIfNeeded(
                activityID: visibleActivityID,
                card: currentCard,
                activities: currentActivities,
                action: "updated visible"
            )
            recordVisibleCardRequestResult(visibleCardIsReady, isInitialLaunch: isInitialLaunch)
        } else {
            if mayCreateVisibleCard {
                do {
                    _ = try publisher.request(currentCard)
                    log(action: currentCard.relevanceDate > .now ? "booked" : "requested", card: currentCard)
                    visibleCardIsReady = true
                } catch {
                    logger.error("activity request refused code=\((error as NSError).code, privacy: .public)")
                    visibleCardIsReady = false
                }
                recordVisibleCardRequestResult(visibleCardIsReady, isInitialLaunch: isInitialLaunch)
            } else {
                visibleCardIsReady = false
                recordVisibleCardRequestResult(nil, isInitialLaunch: isInitialLaunch)
            }
        }

        guard visibleCardIsReady else { return }
        await endActivities(plan.activeCardsToEnd, from: currentActivities, action: "end obsolete")
        guard mayBookMissingCards else { return }
        var bookingWasRefused = false
        for futureCard in plan.futureCardsToBook {
            do {
                _ = try publisher.request(futureCard)
                log(action: futureCard.relevanceDate > .now ? "booked" : "requested", card: futureCard)
            } catch {
                bookingWasRefused = true
                logger.error("activity request refused code=\((error as NSError).code, privacy: .public)")
                logger.error("activity booking stopped after refusal code=\((error as NSError).code, privacy: .public)")
                if error is LiveActivityBookingRefusal, usesPairedCoverage {
                    pairedCoverageCapacityRefusal = phaseKey
                } else if error is LiveActivityBookingRefusal {
                    await recoverAfterCapacityRefusal(state: state)
                } else if !(error is LiveActivityBookingRefusal) {
                    await reconcileWithoutBooking(state: state)
                }
                break
            }
        }
        if startsWithPairedCoverage && !bookingWasRefused {
            await expandPairedStartCoverage(state: state)
        }
    }

    private func reconcileWithoutBooking(state: TimerSyncState) async {
        await reconcile(LiveActivityReconciliationRequest(
            state: state,
            policy: .backgroundRefresh
        ))
    }

    private func updateVisibleCardIfNeeded(
        activityID: String,
        card: LiveActivityCardPlan,
        activities: [LiveActivityActivitySnapshot],
        action: String
    ) async -> Bool {
        if activities.first(where: { $0.id == activityID })?.card.matches(card) == true {
            return true
        }
        guard await publisher.update(activityID: activityID, card: card, alertPhase: nil) else {
            return false
        }
        log(action: action, card: card)
        return true
    }

    private func recordVisibleCardRequestResult(_ succeeded: Bool?, isInitialLaunch: Bool) {
        guard let succeeded else {
            if isInitialLaunch { launchVisibleCardRequestWasRefused = false }
            return
        }
        if succeeded {
            launchVisibleCardRequestWasRefused = false
        } else if isInitialLaunch {
            launchVisibleCardRequestWasRefused = true
        }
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
        state: TimerSyncState,
        activities: [LiveActivityActivitySnapshot],
        mayBookMissingCards: Bool = true,
        maximumBookedCards: Int = LiveActivityPlanner.maximumBookedCards
    ) -> LiveActivityReconciliationPlan {
        LiveActivityPlanner.plan(
            state: state,
            activities: activities,
            now: .now,
            mayBookMissingCards: mayBookMissingCards,
            maximumBookedCards: maximumBookedCards
        )
    }

    private func hasUpcomingPhaseCard(
        in activities: [LiveActivityActivitySnapshot],
        boundaries: [PhaseBoundary]
    ) -> Bool {
        let upcomingBoundaries = boundaries.dropFirst()
        return activities.contains { activity in
            upcomingBoundaries.contains { boundary in
                activity.card.phase == boundary.phase
                    && activity.card.sessionIndex == boundary.sessionIndex
            }
        }
    }

    private func expandPairedStartCoverage(state: TimerSyncState) async {
        let activities = await publisher.activities()
        let plan = makePlan(
            state: state,
            activities: activities,
            maximumBookedCards: LiveActivityPlanner.maximumBookedCards
        )

        let firstExpansionBoundaryIndex = (Self.pairedStartFutureCardLimit + 1) * 2

        // Continue beyond the four-card seed before filling earlier phases already covered by pairs.
        let expansionCards = plan.futureCardsToBook.sorted { first, second in
            let firstIndex = boundaryIndex(
                phase: first.phase,
                sessionIndex: first.sessionIndex,
                in: state.upcomingBoundaries
            ) ?? Int.max
            let secondIndex = boundaryIndex(
                phase: second.phase,
                sessionIndex: second.sessionIndex,
                in: state.upcomingBoundaries
            ) ?? Int.max
            let firstContinuesCoverage = firstIndex == firstExpansionBoundaryIndex
            let secondContinuesCoverage = secondIndex == firstExpansionBoundaryIndex
            if firstContinuesCoverage != secondContinuesCoverage {
                return firstContinuesCoverage
            }
            return firstIndex < secondIndex
        }

        // Keep the accepted paired cards intact if the system refuses any expansion request.
        for futureCard in expansionCards {
            do {
                _ = try publisher.request(futureCard)
                log(action: futureCard.relevanceDate > .now ? "booked" : "requested", card: futureCard)
            } catch {
                pairedCoverageCapacityRefusal = LiveActivityPhaseKey(state: state)
                logger.error("activity expansion stopped after refusal code=\((error as NSError).code, privacy: .public)")
                return
            }
        }

        if let currentCard = plan.currentCard,
           let visibleActivityID = plan.visibleActivityID {
            _ = await updateVisibleCardIfNeeded(
                activityID: visibleActivityID,
                card: currentCard,
                activities: activities,
                action: "updated visible after paired coverage expansion"
            )
        }
        for update in plan.bookedCardsToUpdate {
            if await updateBookedCard(update, among: activities) {
                log(action: "updated booked after paired coverage expansion", card: update.card)
            }
        }
        await endActivities(plan.bookedCardsToCancel, from: activities, action: "cancel obsolete booked after expansion")
        await endActivities(plan.activeCardsToEnd, from: activities, action: "end obsolete after expansion")
    }

    private func boundaryIndex(
        phase: Phase,
        sessionIndex: Int,
        in boundaries: [PhaseBoundary]
    ) -> Int? {
        boundaries.firstIndex {
            $0.phase == phase && $0.sessionIndex == sessionIndex
        }
    }

    private func waitForActivityFollowUp(
        _ identifiers: [String],
        startingWith initialActivities: [LiveActivityActivitySnapshot],
        until condition: ActivityFollowUpCondition
    ) async -> [LiveActivityActivitySnapshot] {
        var activities = initialActivities
        for _ in 0..<20 {
            let isStillWaiting = identifiers.contains { identifier in
                guard let current = activities.first(where: { $0.id == identifier }) else { return false }
                switch condition {
                case .activeOrGone: return current.lifecycle == .pending
                case .gone: return true
                }
            }
            guard isStillWaiting else { return activities }
            await cancellationWaiter.wait()
            activities = await publisher.activities()
        }

        let identifiersToEnd = identifiers.filter { identifier in
            guard let current = activities.first(where: { $0.id == identifier }) else { return false }
            switch condition {
            case .activeOrGone: return current.lifecycle == .pending
            case .gone: return true
            }
        }
        for identifier in identifiersToEnd {
            guard let activity = activities.first(where: { $0.id == identifier }) else { continue }
            let action = condition == .activeOrGone ? "cancel pending card that did not start" : "cancel booked"
            log(action: action, card: activity.card)
            await publisher.end(activityID: identifier)
        }

        guard !identifiersToEnd.isEmpty else { return activities }
        let activitiesAfterEnding = await publisher.activities()
        guard condition == .activeOrGone else { return activitiesAfterEnding }
        return await waitForActivityFollowUp(identifiers, startingWith: activitiesAfterEnding, until: .gone)
    }

    private func endActivities(
        _ identifiers: [String],
        from activities: [LiveActivityActivitySnapshot],
        action: String
    ) async {
        for identifier in identifiers {
            guard let activity = activities.first(where: { $0.id == identifier }) else { continue }
            log(action: action, card: activity.card)
            await publisher.end(activityID: identifier)
        }
    }

    private func recoverAfterCapacityRefusal(state: TimerSyncState) async {
        let sessionsPerCycle = state.sessionsPerCycle
        let upcomingBoundaries = state.upcomingBoundaries
        var activities = await publisher.activities()
        var maximumBookedCards = bookedFutureCardCount(
            in: activities,
            sessionsPerCycle: sessionsPerCycle,
            upcomingBoundaries: upcomingBoundaries
        )

        for _ in 0...LiveActivityPlanner.maximumBookedCards {
            let plan = makePlan(
                state: state,
                activities: activities,
                maximumBookedCards: maximumBookedCards
            )

            if let currentCard = plan.currentCard,
               let visibleActivityID = plan.visibleActivityID {
                _ = await updateVisibleCardIfNeeded(
                    activityID: visibleActivityID,
                    card: currentCard,
                    activities: activities,
                    action: "updated visible after capacity refusal"
                )
            }
            for update in plan.bookedCardsToUpdate {
                if await updateBookedCard(update, among: activities) {
                    log(action: "updated booked after capacity refusal", card: update.card)
                }
            }

            if !plan.bookedCardsToCancel.isEmpty {
                await endActivities(plan.bookedCardsToCancel, from: activities, action: "cancel booked")
                let activitiesAfterCancellation = await publisher.activities()
                activities = await waitForActivityFollowUp(
                    plan.bookedCardsToCancel,
                    startingWith: activitiesAfterCancellation,
                    until: .gone
                )
            }

            var capacityWasRefusedAgain = false
            for futureCard in plan.futureCardsToBook {
                do {
                    _ = try publisher.request(futureCard)
                    log(action: futureCard.relevanceDate > .now ? "booked" : "requested", card: futureCard)
                } catch {
                    logger.error("activity request refused code=\((error as NSError).code, privacy: .public)")
                    guard error is LiveActivityBookingRefusal else {
                        await reconcileWithoutBooking(state: state)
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
                    relevanceDate: upcomingBoundaries[index - 1].phaseEnd,
                    alertPhase: nil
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

nonisolated private struct LiveActivityReconciliationRequest: Sendable {
    let state: TimerSyncState
    let policy: LiveActivityReconciliationPolicy
}

nonisolated private struct LiveActivityPhaseKey: Equatable, Sendable {
    let phase: Phase
    let sessionIndex: Int
    let cycleRules: CycleRules
    let upcomingBoundaries: [PhaseBoundary]

    init?(state: TimerSyncState) {
        guard !state.upcomingBoundaries.isEmpty else { return nil }
        self.phase = state.phase
        self.sessionIndex = state.sessionIndex
        self.cycleRules = state.cycleRules
        self.upcomingBoundaries = state.upcomingBoundaries
    }
}

nonisolated private enum LiveActivityReconciliationPolicy: Sendable {
    case transition(TimerEngine.TransitionKind)
    case launch
    case active(launchVisibleCardRequestWasRefused: Bool)
    case backgroundRefresh

    var mayCreateVisibleCard: Bool {
        switch self {
        case .launch: true
        case .active(let wasRefused): wasRefused
        case .backgroundRefresh: false
        case .transition(let kind): switch kind {
        case .started, .startedNext, .reconciled: true
        case .resumed, .paused, .completed, .skipped, .reset, .reanchored: false
        }
        }
    }

    var mayBookMissingCards: Bool {
        switch self {
        case .active: true
        case .launch, .backgroundRefresh: false
        case .transition(let kind): switch kind {
        case .started, .resumed, .startedNext, .reconciled, .reanchored: true
        case .paused, .completed, .skipped, .reset: false
        }
        }
    }

    var isInitialLaunch: Bool {
        if case .launch = self { return true }
        return false
    }

}

nonisolated private enum LiveActivityControllerEvent: Sendable {
    case reconcile(LiveActivityReconciliationRequest, CheckedContinuation<Void, Never>?)
    case flush(CheckedContinuation<Void, Never>)
}
