import Foundation
import OSLog

protocol LiveActivityCancellationWaiting: Sendable {
    nonisolated func wait() async
}

protocol LiveActivityBookingRetryWaiting: Sendable {
    nonisolated func waitBeforeRetry() async
}

nonisolated struct SystemLiveActivityCancellationWaiter: LiveActivityCancellationWaiting {
    func wait() async {
        try? await Task.sleep(for: .milliseconds(100))
    }
}

nonisolated struct SystemLiveActivityBookingRetryWaiter: LiveActivityBookingRetryWaiting {
    func waitBeforeRetry() async {
        try? await Task.sleep(for: .seconds(1))
    }
}

actor LiveActivityController {
    private let publisher: any LiveActivityPublishing
    private let cancellationWaiter: any LiveActivityCancellationWaiting
    private let bookingRetryWaiter: any LiveActivityBookingRetryWaiting
    private let logger = Logger(subsystem: "app.passata.Passata", category: "live-activity")
    private let relay = StateChangeRelay<LiveActivityControllerEvent>()
    private var launchVisibleCardRequestWasRefused = false

    init(
        publisher: any LiveActivityPublishing = SystemLiveActivityPublisher(),
        cancellationWaiter: any LiveActivityCancellationWaiting = SystemLiveActivityCancellationWaiter(),
        bookingRetryWaiter: any LiveActivityBookingRetryWaiting = SystemLiveActivityBookingRetryWaiter()
    ) {
        self.publisher = publisher
        self.cancellationWaiter = cancellationWaiter
        self.bookingRetryWaiter = bookingRetryWaiter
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
            activities: activities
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
            } else if await publisher.update(activityID: visibleActivityID, card: currentCard) {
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
                activities: currentActivities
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
                activities: currentActivities
            )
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
                visibleCardIsReady = await publisher.update(activityID: visibleActivityID, card: currentCard)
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
                visibleCardIsReady = await request(currentCard, retryAfterRefusal: false)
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
            guard await request(futureCard, retryAfterRefusal: true) else { break }
        }
    }

    private func visibleActivityIsInSync(
        activityID: String,
        card: LiveActivityCardPlan,
        activities: [LiveActivityActivitySnapshot]
    ) -> Bool {
        activities.first(where: { $0.id == activityID })?.card.matches(card) == true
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

    @discardableResult
    private func request(_ card: LiveActivityCardPlan, retryAfterRefusal: Bool) async -> Bool {
        let attemptCount = retryAfterRefusal ? 2 : 1
        for attempt in 0..<attemptCount {
            do {
                _ = try publisher.request(card)
                log(action: card.relevanceDate > .now ? "booked" : "requested", card: card)
                return true
            } catch {
                logger.error("activity request refused code=\((error as NSError).code, privacy: .public)")
                guard retryAfterRefusal, attempt == 0 else { return false }
                await bookingRetryWaiter.waitBeforeRetry()
            }
        }
        return false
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
