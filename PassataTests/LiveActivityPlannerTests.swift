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
                            XCTAssertEqual(
                                plan.futureCardsToBook.count,
                                min(
                                    LiveActivityPlanner.maximumBookedCards,
                                    max(0, schedule.boundaries.count - 1)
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
        XCTAssertEqual(
            runningPlan.futureCardsToBook.map(\.phase),
            [.shortBreak, .focus, .shortBreak, .focus, .shortBreak, .focus, .longBreak]
        )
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
        let bookedBoundaries = Array(schedule.boundaries.dropFirst().prefix(7))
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
        XCTAssertEqual(futureCard.phase, .shortBreak)
        XCTAssertEqual(futureCard.alertPhase, .focus)
    }

    func testPlannerReusesExistingPhaseOccurrencesWhenTheCurrentPhaseIsAShortBreak() throws {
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
        XCTAssertEqual(plan.bookedCardsToUpdate.count, 0)
        XCTAssertEqual(plan.currentCard?.phase, .shortBreak)
        XCTAssertEqual(plan.currentCard?.followUp, .complete)
    }

    func testPlannerUpdatesLegacyTwoPhaseCardWithoutCancellingItsPhaseOccurrence() throws {
        let start = Date(timeIntervalSinceReferenceDate: 1_000)
        let rules = CycleRules(sessionsPerCycle: 4)
        let schedule = PhaseSchedule(
            startingPhase: .shortBreak,
            sessionIndex: 1,
            firstPhaseEnd: start.addingTimeInterval(60),
            rules: rules,
            durations: PhaseDurations(focusSeconds: 120, shortBreakSeconds: 60, longBreakSeconds: 180)
        )
        let secondFocus = LiveActivityCardPlan(
            phase: .focus,
            sessionIndex: 2,
            sessionsPerCycle: 4,
            render: .running(
                phaseStart: schedule.boundaries[0].phaseEnd,
                phaseEnd: schedule.boundaries[1].phaseEnd
            ),
            followUp: .phase(
                phase: .shortBreak,
                sessionIndex: 2,
                phaseStart: schedule.boundaries[1].phaseEnd,
                phaseEnd: schedule.boundaries[2].phaseEnd
            ),
            relevanceDate: schedule.boundaries[0].phaseEnd
        )
        let legacyActivity = LiveActivityActivitySnapshot(
            id: "legacy-two-phase-focus",
            lifecycle: .pending,
            card: secondFocus
        )

        let plan = LiveActivityPlanner.plan(
            phase: .shortBreak,
            sessionIndex: 1,
            sessionsPerCycle: 4,
            render: .running(phaseStart: start, phaseEnd: schedule.boundaries[0].phaseEnd),
            cycleRules: rules,
            upcomingBoundaries: schedule.boundaries,
            activities: [legacyActivity],
            now: start
        )

        XCTAssertEqual(plan.bookedCardsToCancel, [])
        let update = try XCTUnwrap(plan.bookedCardsToUpdate.first)
        XCTAssertEqual(update.activityID, legacyActivity.id)
        XCTAssertEqual(update.card.phase, .focus)
        XCTAssertEqual(update.card.sessionIndex, 2)
        XCTAssertEqual(update.card.followUp, .complete)
        XCTAssertFalse(plan.futureCardsToBook.contains { $0.phase == .focus && $0.sessionIndex == 2 })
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
        boundaries.count > 1 || rules.endsCycle(after: phase, sessionIndex: session) ? .complete : .waiting
    }
}
