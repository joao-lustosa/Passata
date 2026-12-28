import Foundation
import XCTest
@testable import Passata

@MainActor
final class LiveActivityPlannerTests: XCTestCase {
    func testPlannerUsesCycleAndAutoStartRulesAcrossSessionCountsAndStartingPhases() {
        let now = Date(timeIntervalSinceReferenceDate: 1_000)
        let durations = PhaseDurations(focusSeconds: 120, shortBreakSeconds: 60, longBreakSeconds: 180)
        for sessions in [1, 4, 12] {
            for longBreakEnabled in [false, true] {
                for autoStartBreaks in [false, true] {
                    for autoStartFocus in [false, true] {
                        for (phase, session) in [
                            (Phase.focus, 1),
                            (.focus, sessions),
                            (.shortBreak, min(2, sessions)),
                            (.longBreak, sessions)
                        ] {
                            let rules = CycleRules(
                                sessionsPerCycle: sessions,
                                longBreakEnabled: longBreakEnabled,
                                autoStartBreaks: autoStartBreaks,
                                autoStartFocus: autoStartFocus
                            )
                            let schedule = PhaseSchedule(
                                startingPhase: phase,
                                sessionIndex: session,
                                firstPhaseEnd: now.addingTimeInterval(120),
                                rules: rules,
                                durations: durations
                            )
                            let plan = LiveActivityPlanner.plan(
                                phase: phase,
                                sessionIndex: session,
                                sessionsPerCycle: sessions,
                                render: .running(phaseStart: now, phaseEnd: now.addingTimeInterval(120)),
                                cycleRules: rules,
                                upcomingBoundaries: schedule.boundaries,
                                activities: [],
                                now: now
                            )

                            XCTAssertEqual(plan.currentCard?.phase, phase)
                            XCTAssertEqual(plan.currentCard?.sessionIndex, session)
                            let firstFutureBoundaryIndex = phase == .shortBreak ? 1 : 2
                            XCTAssertEqual(
                                plan.futureCardsToBook.count,
                                min(
                                    LiveActivityPlanner.maximumBookedCards,
                                    max(0, (schedule.boundaries.count - firstFutureBoundaryIndex + 1) / 2)
                                )
                            )
                            XCTAssertEqual(plan.currentCard?.followUp, expectedFollowUp(
                                phase: phase,
                                session: session,
                                rules: rules,
                                boundaries: schedule.boundaries
                            ))
                        }
                    }
                }
            }
        }
    }

    func testPlannerKeepsMatchingCardsCancelsWrongBookingsAndUpdatesNewestVisibleCard() {
        let now = Date(timeIntervalSinceReferenceDate: 1_000)
        let rules = CycleRules(sessionsPerCycle: 4)
        let schedule = PhaseSchedule(
            startingPhase: .focus,
            sessionIndex: 1,
            firstPhaseEnd: now.addingTimeInterval(120),
            rules: rules,
            durations: PhaseDurations(focusSeconds: 120, shortBreakSeconds: 60, longBreakSeconds: 180)
        )
        let current = runningCard(phase: .focus, session: 1, start: now, end: now.addingTimeInterval(120), rules: rules, schedule: schedule.boundaries)
        let wrongBooked = runningCard(phase: .focus, session: 2, start: now.addingTimeInterval(120), end: now.addingTimeInterval(240), rules: rules, schedule: [])
        let visible = runningCard(phase: .focus, session: 1, start: now, end: now.addingTimeInterval(120), rules: rules, schedule: schedule.boundaries)
        let activities = [
            LiveActivityActivitySnapshot(id: "current", lifecycle: .active, card: visible),
            LiveActivityActivitySnapshot(id: "stale-booking", lifecycle: .pending, card: wrongBooked)
        ]

        let plan = LiveActivityPlanner.plan(
            phase: .focus,
            sessionIndex: 1,
            sessionsPerCycle: 4,
            render: current.render,
            cycleRules: rules,
            upcomingBoundaries: schedule.boundaries,
            activities: activities,
            now: now
        )

        XCTAssertEqual(plan.visibleActivityID, "current")
        XCTAssertEqual(plan.bookedCardsToCancel, ["stale-booking"])
        XCTAssertEqual(plan.activeCardsToEnd, [])
        XCTAssertFalse(plan.shouldRequestVisibleCard)
    }

    func testPlannerKeepsCurrentCardAndEndsAllCardsWhenIdle() {
        let now = Date(timeIntervalSinceReferenceDate: 1_000)
        let rules = CycleRules(sessionsPerCycle: 4)
        let schedule = PhaseSchedule(
            startingPhase: .focus,
            sessionIndex: 1,
            firstPhaseEnd: now.addingTimeInterval(120),
            rules: rules,
            durations: PhaseDurations(focusSeconds: 120, shortBreakSeconds: 60, longBreakSeconds: 180)
        )
        let current = runningCard(phase: .focus, session: 1, start: now, end: now.addingTimeInterval(120), rules: rules, schedule: schedule.boundaries)
        let old = LiveActivityActivitySnapshot(id: "old", lifecycle: .active, card: current)
        let pending = LiveActivityActivitySnapshot(id: "pending", lifecycle: .pending, card: current)

        let runningPlan = LiveActivityPlanner.plan(
            phase: .focus,
            sessionIndex: 1,
            sessionsPerCycle: 4,
            render: current.render,
            cycleRules: rules,
            upcomingBoundaries: schedule.boundaries,
            activities: [old, pending],
            now: now
        )
        let idlePlan = LiveActivityPlanner.plan(
            phase: .focus,
            sessionIndex: 1,
            sessionsPerCycle: 4,
            render: .idle(phaseDurationSeconds: 120),
            cycleRules: rules,
            upcomingBoundaries: [],
            activities: [old, pending],
            now: now
        )

        XCTAssertEqual(LiveActivityPlanner.maximumBookedCards, 7)
        XCTAssertEqual(runningPlan.futureCardsToBook.map(\.phase), [.focus, .focus, .focus])
        XCTAssertEqual(runningPlan.visibleActivityID, "old")
        XCTAssertNil(idlePlan.currentCard)
        XCTAssertEqual(idlePlan.bookedCardsToCancel, ["pending"])
        XCTAssertEqual(idlePlan.activeCardsToEnd, ["old"])
    }

    func testPlannerBooksNearestSevenCardsFromALongCycle() {
        let now = Date(timeIntervalSinceReferenceDate: 1_000)
        let rules = CycleRules(
            sessionsPerCycle: 12,
            autoStartBreaks: true,
            autoStartFocus: true
        )
        let schedule = PhaseSchedule(
            startingPhase: .focus,
            sessionIndex: 1,
            firstPhaseEnd: now.addingTimeInterval(120),
            rules: rules,
            durations: PhaseDurations(focusSeconds: 120, shortBreakSeconds: 60, longBreakSeconds: 180)
        )

        let plan = LiveActivityPlanner.plan(
            phase: .focus,
            sessionIndex: 1,
            sessionsPerCycle: 12,
            render: .running(phaseStart: now, phaseEnd: now.addingTimeInterval(120)),
            cycleRules: rules,
            upcomingBoundaries: schedule.boundaries,
            activities: [],
            now: now
        )

        XCTAssertEqual(plan.futureCardsToBook.count, 7)
        let bookedBoundaries = stride(from: 2, to: schedule.boundaries.count, by: 2).prefix(7).map {
            schedule.boundaries[$0]
        }
        XCTAssertEqual(plan.futureCardsToBook.map(\.phase), bookedBoundaries.map(\.phase))
        XCTAssertEqual(
            plan.futureCardsToBook.map(\.sessionIndex),
            bookedBoundaries.map(\.sessionIndex)
        )
    }

    func testBookedCardAlertDescribesThePhaseThatJustEnded() throws {
        let start = Date(timeIntervalSinceReferenceDate: 1_000)
        let rules = CycleRules(sessionsPerCycle: 2)
        let schedule = PhaseSchedule(
            startingPhase: .focus,
            sessionIndex: 1,
            firstPhaseEnd: start.addingTimeInterval(30),
            rules: rules,
            durations: PhaseDurations(focusSeconds: 30, shortBreakSeconds: 10, longBreakSeconds: 20)
        )
        let plan = LiveActivityPlanner.plan(
            phase: .focus,
            sessionIndex: 1,
            sessionsPerCycle: 2,
            render: .running(phaseStart: start, phaseEnd: start.addingTimeInterval(30)),
            cycleRules: rules,
            upcomingBoundaries: schedule.boundaries,
            activities: [],
            now: start
        )

        let futureCard = try XCTUnwrap(plan.futureCardsToBook.first)
        XCTAssertEqual(futureCard.phase, .focus)
        XCTAssertEqual(futureCard.alertPhase, .shortBreak)
    }

    func testPlannerKeepsTheExistingPairingWhenTheCurrentPhaseIsAShortBreak() throws {
        let focusStart = Date(timeIntervalSinceReferenceDate: 1_000)
        let breakStart = focusStart.addingTimeInterval(120)
        let now = breakStart.addingTimeInterval(10)
        let rules = CycleRules(sessionsPerCycle: 4)
        let durations = PhaseDurations(focusSeconds: 120, shortBreakSeconds: 60, longBreakSeconds: 180)
        let originalSchedule = PhaseSchedule(
            startingPhase: .focus,
            sessionIndex: 1,
            firstPhaseEnd: breakStart,
            rules: rules,
            durations: durations
        )
        let originalPlan = LiveActivityPlanner.plan(
            phase: .focus,
            sessionIndex: 1,
            sessionsPerCycle: 4,
            render: .running(phaseStart: focusStart, phaseEnd: breakStart),
            cycleRules: rules,
            upcomingBoundaries: originalSchedule.boundaries,
            activities: [],
            now: focusStart
        )
        let visibleFocusCard = try XCTUnwrap(originalPlan.currentCard)
        let previouslyBookedCards = originalPlan.futureCardsToBook.enumerated().map { index, card in
            LiveActivityActivitySnapshot(id: "booked-\(index)", lifecycle: .pending, card: card)
        }
        let activities = [
            LiveActivityActivitySnapshot(id: "visible-focus", lifecycle: .stale, card: visibleFocusCard)
        ] + previouslyBookedCards
        let breakSchedule = PhaseSchedule(
            startingPhase: .shortBreak,
            sessionIndex: 1,
            firstPhaseEnd: breakStart.addingTimeInterval(60),
            rules: rules,
            durations: durations
        )

        let plan = LiveActivityPlanner.plan(
            phase: .shortBreak,
            sessionIndex: 1,
            sessionsPerCycle: 4,
            render: .running(phaseStart: breakStart, phaseEnd: breakStart.addingTimeInterval(60)),
            cycleRules: rules,
            upcomingBoundaries: breakSchedule.boundaries,
            activities: activities,
            now: now
        )

        XCTAssertEqual(plan.visibleActivityID, "visible-focus")
        XCTAssertEqual(plan.bookedCardsToCancel, [])
        XCTAssertEqual(plan.activeCardsToEnd, [])
        XCTAssertEqual(plan.futureCardsToBook, [])
        XCTAssertEqual(plan.currentCard?.phase, .shortBreak)
        XCTAssertEqual(plan.currentCard?.followUp, .phase(
            phase: .focus,
            sessionIndex: 2,
            phaseStart: breakStart.addingTimeInterval(60),
            phaseEnd: breakStart.addingTimeInterval(180)
        ))
    }

    private func runningCard(
        phase: Phase,
        session: Int,
        start: Date,
        end: Date,
        rules: CycleRules,
        schedule: [PhaseBoundary]
    ) -> LiveActivityCardPlan {
        let followUp: PassataActivityFollowUp = if schedule.count > 1 {
            .phase(
                phase: schedule[1].phase,
                sessionIndex: schedule[1].sessionIndex,
                phaseStart: schedule[0].phaseEnd,
                phaseEnd: schedule[1].phaseEnd
            )
        } else if rules.endsCycle(after: phase, sessionIndex: session) {
            .complete
        } else {
            .waiting
        }
        return LiveActivityCardPlan(
            phase: phase,
            sessionIndex: session,
            sessionsPerCycle: rules.sessionsPerCycle,
            render: .running(phaseStart: start, phaseEnd: end),
            followUp: followUp,
            relevanceDate: start
        )
    }

    private func expectedFollowUp(
        phase: Phase,
        session: Int,
        rules: CycleRules,
        boundaries: [PhaseBoundary]
    ) -> PassataActivityFollowUp {
        guard boundaries.count > 1 else {
            return rules.endsCycle(after: phase, sessionIndex: session) ? .complete : .waiting
        }
        return .phase(
            phase: boundaries[1].phase,
            sessionIndex: boundaries[1].sessionIndex,
            phaseStart: boundaries[0].phaseEnd,
            phaseEnd: boundaries[1].phaseEnd
        )
    }
}
