import Foundation

nonisolated enum PlannedActivityLifecycle: Equatable, Sendable {
    case active
    case stale
    case pending
}

nonisolated struct LiveActivityCardPlan: Equatable, Sendable {
    let phase: Phase
    let sessionIndex: Int
    let sessionsPerCycle: Int
    let render: RenderState
    let followUp: PassataActivityFollowUp?
    let relevanceDate: Date
    let alertPhase: Phase?

    init(
        phase: Phase,
        sessionIndex: Int,
        sessionsPerCycle: Int,
        render: RenderState,
        followUp: PassataActivityFollowUp?,
        relevanceDate: Date,
        alertPhase: Phase? = nil
    ) {
        self.phase = phase
        self.sessionIndex = sessionIndex
        self.sessionsPerCycle = sessionsPerCycle
        self.render = render
        self.followUp = followUp
        self.relevanceDate = relevanceDate
        self.alertPhase = alertPhase
    }

    var staleDate: Date? {
        guard case .running(_, let phaseEnd) = render else { return nil }
        return phaseEnd
    }

    func matches(_ other: LiveActivityCardPlan, tolerance: TimeInterval = 0.5) -> Bool {
        phase == other.phase
            && sessionIndex == other.sessionIndex
            && sessionsPerCycle == other.sessionsPerCycle
            && render.matches(other.render, tolerance: tolerance)
            && followUp.matches(other.followUp, tolerance: tolerance)
    }

    func matchesOccurrence(of other: LiveActivityCardPlan, tolerance: TimeInterval = 0.5) -> Bool {
        phase == other.phase
            && sessionIndex == other.sessionIndex
            && render.matches(other.render, tolerance: tolerance)
    }

    func carrying(_ followUp: PassataActivityFollowUp?) -> LiveActivityCardPlan {
        LiveActivityCardPlan(
            phase: phase,
            sessionIndex: sessionIndex,
            sessionsPerCycle: sessionsPerCycle,
            render: render,
            followUp: followUp,
            relevanceDate: relevanceDate,
            alertPhase: alertPhase
        )
    }
}

nonisolated struct LiveActivityActivitySnapshot: Equatable, Sendable {
    let id: String
    let lifecycle: PlannedActivityLifecycle
    let card: LiveActivityCardPlan
}

nonisolated struct LiveActivityCardUpdate: Equatable, Sendable {
    let activityID: String
    let card: LiveActivityCardPlan
}

nonisolated enum LiveActivityBookingRefusal: Error, Sendable {
    case capacityLimit
}

nonisolated struct LiveActivityReconciliationPlan: Equatable, Sendable {
    let currentCard: LiveActivityCardPlan?
    let visibleActivityID: String?
    let pendingCurrentActivityID: String?
    let bookedCardsToCancel: [String]
    let activeCardsToEnd: [String]
    let bookedCardsToUpdate: [LiveActivityCardUpdate]
    let futureCardsToBook: [LiveActivityCardPlan]

    var shouldRequestVisibleCard: Bool { currentCard != nil && visibleActivityID == nil }
}

nonisolated enum LiveActivityPlanner {
    static let maximumBookedCards = 7

    static func plan(
        phase: Phase,
        sessionIndex: Int,
        sessionsPerCycle: Int,
        render: RenderState,
        cycleRules: CycleRules,
        upcomingBoundaries: [PhaseBoundary],
        activities: [LiveActivityActivitySnapshot],
        now: Date,
        mayBookMissingCards: Bool = true,
        maximumBookedCards: Int = maximumBookedCards
    ) -> LiveActivityReconciliationPlan {
        let futureCards = currentCardIsPossible(render: render)
            ? futureCards(
                sessionsPerCycle: sessionsPerCycle,
                cycleRules: cycleRules,
                upcomingBoundaries: upcomingBoundaries,
                maximumBookedCards: maximumBookedCards,
                activities: activities,
                mayBookMissingCards: mayBookMissingCards
            )
            : []
        let currentCard = currentCard(
            phase: phase,
            sessionIndex: sessionIndex,
            sessionsPerCycle: sessionsPerCycle,
            render: render,
            cycleRules: cycleRules,
            upcomingBoundaries: upcomingBoundaries,
            hasDedicatedNextPhase: upcomingBoundaries.count > 1 && futureCards.contains {
                $0.matchesOccurrence(of: phaseCard(
                    at: 1,
                    sessionsPerCycle: sessionsPerCycle,
                    boundaries: upcomingBoundaries,
                    followUp: nil
                ))
            },
            now: now
        )
        let desiredCards = [currentCard].compactMap { $0 } + futureCards

        var matchingActivityIDs: Set<String> = []
        var pendingCurrentActivityID: String?
        var bookedCardsToUpdate: [LiveActivityCardUpdate] = []
        var selectedActivities: [LiveActivityActivitySnapshot?] = []
        for (index, desiredCard) in desiredCards.enumerated() {
            let exactMatches = activities.filter {
                !matchingActivityIDs.contains($0.id) && $0.card.matches(desiredCard)
            }
            let occurrenceMatches = activities.filter {
                !matchingActivityIDs.contains($0.id) && $0.card.matchesOccurrence(of: desiredCard)
            }
            let candidates = exactMatches.isEmpty ? occurrenceMatches : exactMatches
            let selectedActivity = candidates.max { first, second in
                let firstPriority = priority(for: first.lifecycle, isCurrent: index == 0)
                let secondPriority = priority(for: second.lifecycle, isCurrent: index == 0)
                if firstPriority == secondPriority {
                    return first.card.relevanceDate < second.card.relevanceDate
                }
                return firstPriority < secondPriority
            }
            selectedActivities.append(selectedActivity)
            guard let selectedActivity else { continue }
            matchingActivityIDs.insert(selectedActivity.id)
            if index == 0, selectedActivity.lifecycle == .pending {
                pendingCurrentActivityID = selectedActivity.id
            } else if index > 0, !selectedActivity.card.matches(desiredCard) {
                bookedCardsToUpdate.append(LiveActivityCardUpdate(
                    activityID: selectedActivity.id,
                    card: desiredCard
                ))
            }
        }
        let matchingVisible = selectedActivities.first?.flatMap { activity in
            activity.lifecycle == .pending ? nil : activity
        }
        let visibleCandidate = matchingVisible ?? activities
            .filter { $0.lifecycle != .pending }
            .max { $0.card.relevanceDate < $1.card.relevanceDate }
        let visibleActivityID = currentCard == nil ? nil : visibleCandidate?.id
        let keptIDs = Set(matchingActivityIDs).union(visibleActivityID.map { [$0] } ?? [])

        let bookedCardsToCancel = activities
            .filter { $0.lifecycle == .pending && !keptIDs.contains($0.id) }
            .map(\.id)
        let activeCardsToEnd = activities
            .filter { $0.lifecycle != .pending && !keptIDs.contains($0.id) }
            .map(\.id)
        let futureCardsToBook = futureCards.filter { future in
            !activities.contains(where: { $0.card.matchesOccurrence(of: future) })
        }

        return LiveActivityReconciliationPlan(
            currentCard: currentCard,
            visibleActivityID: visibleActivityID,
            pendingCurrentActivityID: pendingCurrentActivityID,
            bookedCardsToCancel: bookedCardsToCancel,
            activeCardsToEnd: activeCardsToEnd,
            bookedCardsToUpdate: bookedCardsToUpdate,
            futureCardsToBook: futureCardsToBook
        )
    }

    private static func currentCardIsPossible(render: RenderState) -> Bool {
        isRunning(render) || isPaused(render)
    }

    private static func priority(for lifecycle: PlannedActivityLifecycle, isCurrent: Bool) -> Int {
        switch lifecycle {
        case .pending: isCurrent ? 0 : 2
        case .active, .stale: isCurrent ? 2 : 1
        }
    }

    private static func currentCard(
        phase: Phase,
        sessionIndex: Int,
        sessionsPerCycle: Int,
        render: RenderState,
        cycleRules: CycleRules,
        upcomingBoundaries: [PhaseBoundary],
        hasDedicatedNextPhase: Bool,
        now: Date
    ) -> LiveActivityCardPlan? {
        guard isRunning(render) || isPaused(render) else { return nil }
        let followUp = isRunning(render)
            ? currentFollowUp(
                phase: phase,
                sessionIndex: sessionIndex,
                rules: cycleRules,
                boundaries: upcomingBoundaries,
                hasDedicatedNextPhase: hasDedicatedNextPhase
            )
            : nil
        let relevanceDate: Date
        if case .running(let phaseStart, _) = render {
            relevanceDate = phaseStart
        } else {
            relevanceDate = now
        }
        return LiveActivityCardPlan(
            phase: phase,
            sessionIndex: sessionIndex,
            sessionsPerCycle: sessionsPerCycle,
            render: render,
            followUp: followUp,
            relevanceDate: relevanceDate
        )
    }

    private static func futureCards(
        sessionsPerCycle: Int,
        cycleRules: CycleRules,
        upcomingBoundaries: [PhaseBoundary],
        maximumBookedCards: Int,
        activities: [LiveActivityActivitySnapshot],
        mayBookMissingCards: Bool
    ) -> [LiveActivityCardPlan] {
        guard upcomingBoundaries.count > 1 else { return [] }
        let existingBoundaryIndices = Set((1..<upcomingBoundaries.count).filter { index in
            let expected = phaseCard(
                at: index,
                sessionsPerCycle: sessionsPerCycle,
                boundaries: upcomingBoundaries,
                followUp: nil
            )
            return activities.contains { $0.card.matchesOccurrence(of: expected) }
        })
        if !mayBookMissingCards {
            return existingBoundaryIndices.sorted().map { index in
                phaseCard(
                    at: index,
                    sessionsPerCycle: sessionsPerCycle,
                    boundaries: upcomingBoundaries,
                    followUp: followUpAfter(
                        after: index,
                        dedicatedBoundaryIndices: existingBoundaryIndices,
                        rules: cycleRules,
                        boundaries: upcomingBoundaries
                    )
                )
            }
        }

        let availableCardCount = max(1, maximumBookedCards + 1)
        let coveredPhaseCount = min(upcomingBoundaries.count, availableCardCount * 2)
        let singlePhaseCount = min(
            coveredPhaseCount,
            max(0, availableCardCount * 2 - coveredPhaseCount)
        )
        var groups = (0..<singlePhaseCount).map { [$0] }
        var nextIndex = singlePhaseCount
        while nextIndex < coveredPhaseCount {
            groups.append([nextIndex, nextIndex + 1])
            nextIndex += 2
        }

        return groups.dropFirst().map { group in
            let firstIndex = group[0]
            let followUp: PassataActivityFollowUp?
            if group.count > 1 {
                followUp = phaseFollowUp(at: group[1], boundaries: upcomingBoundaries)
            } else {
                followUp = followUpAfter(
                    after: firstIndex,
                    dedicatedBoundaryIndices: Set(groups.dropFirst().map { $0[0] }),
                    rules: cycleRules,
                    boundaries: upcomingBoundaries
                )
            }
            return phaseCard(
                at: firstIndex,
                sessionsPerCycle: sessionsPerCycle,
                boundaries: upcomingBoundaries,
                followUp: followUp
            )
        }
    }

    private static func followUpAfter(
        after boundaryIndex: Int,
        dedicatedBoundaryIndices: Set<Int>,
        rules: CycleRules,
        boundaries: [PhaseBoundary]
    ) -> PassataActivityFollowUp {
        guard boundaryIndex + 1 < boundaries.count else {
            let boundary = boundaries[boundaryIndex]
            return rules.endsCycle(after: boundary.phase, sessionIndex: boundary.sessionIndex)
                ? .complete
                : .waiting
        }
        return dedicatedBoundaryIndices.contains(boundaryIndex + 1)
            ? .complete
            : phaseFollowUp(at: boundaryIndex + 1, boundaries: boundaries)
    }

    private static func phaseCard(
        at index: Int,
        sessionsPerCycle: Int,
        boundaries: [PhaseBoundary],
        followUp: PassataActivityFollowUp?
    ) -> LiveActivityCardPlan {
        let boundary = boundaries[index]
        let phaseStart = boundaries[index - 1].phaseEnd
        return LiveActivityCardPlan(
            phase: boundary.phase,
            sessionIndex: boundary.sessionIndex,
            sessionsPerCycle: sessionsPerCycle,
            render: .running(phaseStart: phaseStart, phaseEnd: boundary.phaseEnd),
            followUp: followUp,
            relevanceDate: phaseStart,
            alertPhase: boundaries[index - 1].phase
        )
    }

    private static func currentFollowUp(
        phase: Phase,
        sessionIndex: Int,
        rules: CycleRules,
        boundaries: [PhaseBoundary],
        hasDedicatedNextPhase: Bool
    ) -> PassataActivityFollowUp {
        guard boundaries.count > 1 else {
            return rules.endsCycle(after: phase, sessionIndex: sessionIndex) ? .complete : .waiting
        }
        if hasDedicatedNextPhase { return .complete }
        return phaseFollowUp(at: 1, boundaries: boundaries)
    }

    private static func phaseFollowUp(at index: Int, boundaries: [PhaseBoundary]) -> PassataActivityFollowUp {
        let boundary = boundaries[index]
        return .phase(
            phase: boundary.phase,
            sessionIndex: boundary.sessionIndex,
            phaseStart: boundaries[index - 1].phaseEnd,
            phaseEnd: boundary.phaseEnd
        )
    }

    private static func isRunning(_ render: RenderState) -> Bool {
        if case .running = render { return true }
        return false
    }

    private static func isPaused(_ render: RenderState) -> Bool {
        if case .paused = render { return true }
        return false
    }
}

private extension RenderState {
    nonisolated func matches(_ other: RenderState, tolerance: TimeInterval) -> Bool {
        switch (self, other) {
        case let (.running(firstStart, firstEnd), .running(secondStart, secondEnd)):
            abs(firstStart.timeIntervalSince(secondStart)) <= tolerance
                && abs(firstEnd.timeIntervalSince(secondEnd)) <= tolerance
        case let (.idle(first), .idle(second)):
            first == second
        case let (.paused(firstRemaining, firstDuration), .paused(secondRemaining, secondDuration)):
            firstRemaining == secondRemaining && firstDuration == secondDuration
        case (.complete, .complete): true
        default: false
        }
    }
}

private extension Optional where Wrapped == PassataActivityFollowUp {
    nonisolated func matches(_ other: Self, tolerance: TimeInterval) -> Bool {
        switch (self, other) {
        case (nil, nil): true
        case let (.some(.phase(firstPhase, firstIndex, firstStart, firstEnd)), .some(.phase(secondPhase, secondIndex, secondStart, secondEnd))):
            firstPhase == secondPhase && firstIndex == secondIndex
                && abs(firstStart.timeIntervalSince(secondStart)) <= tolerance
                && abs(firstEnd.timeIntervalSince(secondEnd)) <= tolerance
        case (.some(.waiting), .some(.waiting)), (.some(.complete), .some(.complete)): true
        default: false
        }
    }
}
