import Foundation
import UserNotifications
import XCTest
@testable import Passata

@MainActor
final class SystemPhaseCompletionNotifierTests: XCTestCase {
    private let deadline = Date(timeIntervalSinceReferenceDate: 2_000_000)

    func testUndeterminedAuthorizationGrantedSchedulesNotification() async throws {
        let center = FakeUserNotificationScheduling()
        center.status = .notDetermined
        let notifier = SystemPhaseCompletionNotifier(center: center)

        let initialResult = await schedule(notifier, at: deadline, phase: .focus)
        XCTAssertEqual(initialResult, .authorizationRequired)

        XCTAssertEqual(center.requestAuthorizationCallCount, 0)
        let authorizationGranted = await notifier.requestAuthorization()
        XCTAssertTrue(authorizationGranted)
        let scheduledResult = await schedule(notifier, at: deadline, phase: .focus)
        XCTAssertEqual(scheduledResult, .completed)
        XCTAssertEqual(center.requestAuthorizationCallCount, 1)
        XCTAssertEqual(center.addedRequests.count, 1)
        let request = try XCTUnwrap(center.addedRequests.first)
        XCTAssertEqual(request.identifier, "phase-completion-0")
        XCTAssertEqual(request.content.title, "Focus session complete")
        XCTAssertEqual(request.content.body, "Time for a break.")
        #if os(macOS)
        XCTAssertNil(request.content.sound)
        #else
        XCTAssertNotNil(request.content.sound)
        #endif
        let trigger = try XCTUnwrap(request.trigger as? UNCalendarNotificationTrigger)
        XCTAssertFalse(trigger.repeats)
        XCTAssertEqual(trigger.dateComponents, Calendar.current.dateComponents(
            [.year, .month, .day, .hour, .minute, .second], from: deadline))
    }

    func testUndeterminedAuthorizationRefusedDoesNotSchedule() async {
        let center = FakeUserNotificationScheduling()
        center.status = .notDetermined
        center.requestAuthorizationResult = .success(false)

        let notifier = SystemPhaseCompletionNotifier(center: center)
        let scheduleResult = await schedule(notifier, at: deadline, phase: .focus)
        XCTAssertEqual(scheduleResult, .authorizationRequired)
        let authorizationGranted = await notifier.requestAuthorization()
        XCTAssertFalse(authorizationGranted)

        XCTAssertEqual(center.requestAuthorizationCallCount, 1)
        XCTAssertTrue(center.addedRequests.isEmpty)
    }

    func testAuthorizationErrorDoesNotSchedule() async {
        let center = FakeUserNotificationScheduling()
        center.status = .notDetermined
        center.requestAuthorizationResult = .failure(TestError.unavailable)

        let notifier = SystemPhaseCompletionNotifier(center: center)
        let scheduleResult = await schedule(notifier, at: deadline, phase: .focus)
        XCTAssertEqual(scheduleResult, .authorizationRequired)
        let authorizationGranted = await notifier.requestAuthorization()
        XCTAssertFalse(authorizationGranted)

        XCTAssertEqual(center.requestAuthorizationCallCount, 1)
        XCTAssertTrue(center.addedRequests.isEmpty)
    }

    func testDeniedAuthorizationDoesNotRequestPermissionOrSchedule() async {
        let center = FakeUserNotificationScheduling()
        center.status = .denied

        await schedule(SystemPhaseCompletionNotifier(center: center), at: deadline, phase: .focus)

        XCTAssertEqual(center.requestAuthorizationCallCount, 0)
        XCTAssertTrue(center.addedRequests.isEmpty)
    }

    func testAuthorizedSchedulesBreakWithoutRequestingPermission() async throws {
        let center = FakeUserNotificationScheduling()

        await schedule(SystemPhaseCompletionNotifier(center: center), at: deadline, phase: .shortBreak)

        XCTAssertEqual(center.requestAuthorizationCallCount, 0)
        XCTAssertEqual(center.addedRequests.count, 1)
        let request = try XCTUnwrap(center.addedRequests.first)
        XCTAssertEqual(request.identifier, "phase-completion-0")
        XCTAssertEqual(request.content.title, "Break complete")
        XCTAssertEqual(request.content.body, "Ready for your next focus session.")
    }

    func testPhaseAlertTitleAndBodyMapFocusAndBreakPhases() {
        XCTAssertEqual(String(localized: SystemPhaseCompletionNotifier.title(for: Phase.focus)), "Focus session complete")
        XCTAssertEqual(String(localized: SystemPhaseCompletionNotifier.body(for: Phase.focus)), "Time for a break.")
        XCTAssertEqual(String(localized: SystemPhaseCompletionNotifier.title(for: Phase.shortBreak)), "Break complete")
        XCTAssertEqual(String(localized: SystemPhaseCompletionNotifier.body(for: Phase.shortBreak)), "Ready for your next focus session.")
        XCTAssertEqual(String(localized: SystemPhaseCompletionNotifier.title(for: Phase.longBreak)), "Break complete")
        XCTAssertEqual(String(localized: SystemPhaseCompletionNotifier.body(for: Phase.longBreak)), "Ready for your next focus session.")
    }

    func testAddErrorIsSwallowedAndLaterSchedulingStillWorks() async {
        let center = FakeUserNotificationScheduling()
        center.addResult = .failure(TestError.unavailable)
        let notifier = SystemPhaseCompletionNotifier(center: center)

        await schedule(notifier, at: deadline, phase: .focus)
        XCTAssertEqual(center.addedRequests.count, 1)
        XCTAssertEqual(center.addedRequests.first?.identifier, "phase-completion-0")
        center.addResult = .success(())
        await schedule(notifier, at: deadline.addingTimeInterval(60), phase: .longBreak)
        XCTAssertEqual(center.addedRequests.count, 2)
        XCTAssertEqual(center.addedRequests.last?.content.title, "Cycle complete")
        XCTAssertEqual(center.requestAuthorizationCallCount, 0)
    }

    func testCancelRemovesOnlyPhaseCompletionIdentifier() async {
        let center = FakeUserNotificationScheduling()

        await SystemPhaseCompletionNotifier(center: center).cancelPending()

        XCTAssertEqual(center.removedIdentifiers, [(0..<16).map { "phase-completion-\($0)" }])
        XCTAssertEqual(center.requestAuthorizationCallCount, 0)
        XCTAssertTrue(center.addedRequests.isEmpty)
    }

    func testSchedulesAnOrderedChainUsingAtMostSixteenStableIdentifiers() async throws {
        let center = FakeUserNotificationScheduling()
        let notifier = SystemPhaseCompletionNotifier(center: center)
        let boundaries = (0..<18).map { index in
            PhaseBoundary(
                phase: index.isMultiple(of: 2) ? .focus : .shortBreak,
                sessionIndex: 1,
                phaseEnd: deadline.addingTimeInterval(TimeInterval(index * 60))
            )
        }

        await notifier.scheduleChain(boundaries)

        XCTAssertEqual(center.addedRequests.count, 16)
        XCTAssertEqual(center.addedRequests.map(\.identifier), (0..<16).map { "phase-completion-\($0)" })
        let firstTrigger = try XCTUnwrap(center.addedRequests.first?.trigger as? UNCalendarNotificationTrigger)
        let secondTrigger = try XCTUnwrap(center.addedRequests[1].trigger as? UNCalendarNotificationTrigger)
        XCTAssertEqual(firstTrigger.dateComponents, Calendar.current.dateComponents(
            [.year, .month, .day, .hour, .minute, .second], from: deadline))
        XCTAssertEqual(secondTrigger.dateComponents, Calendar.current.dateComponents(
            [.year, .month, .day, .hour, .minute, .second], from: deadline.addingTimeInterval(60)))
        XCTAssertEqual(center.addedRequests.map(\.content.title), Array(0..<16).map {
            $0.isMultiple(of: 2) ? "Focus session complete" : "Break complete"
        })
    }

    func testEveryNotificationChoiceCombinationFiltersLiveAndBookedBoundaries() async {
        let rules = CycleRules(sessionsPerCycle: 4)
        let boundaries = [
            PhaseBoundary(phase: .focus, sessionIndex: 1, phaseEnd: deadline),
            PhaseBoundary(phase: .shortBreak, sessionIndex: 1, phaseEnd: deadline.addingTimeInterval(60)),
            PhaseBoundary(phase: .longBreak, sessionIndex: 4, phaseEnd: deadline.addingTimeInterval(120))
        ]
        let kinds: [PhaseNotificationKind] = [.focus, .breakCompletion, .cycle]
        let titles: [PhaseNotificationKind: String] = [
            .focus: "Focus session complete",
            .breakCompletion: "Break complete",
            .cycle: "Cycle complete"
        ]

        for mask in 0..<8 {
            var choices = PhaseNotificationChoices()
            for (index, kind) in kinds.enumerated() {
                choices.setEnabled(mask & (1 << index) != 0, for: kind)
            }
            let center = FakeUserNotificationScheduling()
            let notifier = SystemPhaseCompletionNotifier(center: center)

            await notifier.scheduleChain(boundaries, cycleRules: rules, choices: choices)

            let enabledKinds = kinds.filter(choices.isEnabled(for:))
            XCTAssertEqual(center.addedRequests.count, enabledKinds.count, "mask=\(mask)")
            XCTAssertEqual(center.addedRequests.map(\.content.title), enabledKinds.map { titles[$0, default: ""] },
                           "mask=\(mask)")
            XCTAssertEqual(center.addedRequests.map(\.identifier), enabledKinds.indices.map {
                "phase-completion-\($0)"
            }, "mask=\(mask)")
            XCTAssertEqual(center.removedIdentifiers.count, 1, "mask=\(mask)")
        }
    }

    func testFinalShortBreakUsesTheCycleChoiceWhenLongBreakIsDisabled() async throws {
        let center = FakeUserNotificationScheduling()
        let rules = CycleRules(sessionsPerCycle: 4, longBreakEnabled: false)
        let boundaries = [
            PhaseBoundary(phase: .shortBreak, sessionIndex: 3, phaseEnd: deadline),
            PhaseBoundary(phase: .shortBreak, sessionIndex: 4, phaseEnd: deadline.addingTimeInterval(60))
        ]
        var choices = PhaseNotificationChoices()
        choices.cycle = false

        await SystemPhaseCompletionNotifier(center: center).scheduleChain(
            boundaries,
            cycleRules: rules,
            choices: choices
        )

        XCTAssertEqual(center.addedRequests.count, 1)
        let request = try XCTUnwrap(center.addedRequests.first)
        XCTAssertEqual(request.content.title, "Break complete")
        let trigger = try XCTUnwrap(request.trigger as? UNCalendarNotificationTrigger)
        XCTAssertEqual(trigger.dateComponents, Calendar.current.dateComponents(
            [.year, .month, .day, .hour, .minute, .second], from: deadline))
    }

    func testDisablingAChoiceRemovesPreviouslyBookedRequestsBeforeReplacingTheChain() async {
        let center = FakeUserNotificationScheduling()
        let notifier = SystemPhaseCompletionNotifier(center: center)
        let boundaries = [
            PhaseBoundary(phase: .focus, sessionIndex: 1, phaseEnd: deadline),
            PhaseBoundary(phase: .shortBreak, sessionIndex: 1, phaseEnd: deadline.addingTimeInterval(60))
        ]
        let rules = CycleRules(sessionsPerCycle: 4)

        await notifier.scheduleChain(boundaries, cycleRules: rules, choices: PhaseNotificationChoices())
        var choices = PhaseNotificationChoices()
        choices.focus = false
        await notifier.scheduleChain(boundaries, cycleRules: rules, choices: choices)

        XCTAssertEqual(center.removedIdentifiers.count, 2)
        XCTAssertEqual(center.addedRequests.map(\.identifier), [
            "phase-completion-0", "phase-completion-1", "phase-completion-0"
        ])
        XCTAssertEqual(center.addedRequests.last?.content.title, "Break complete")
    }

    private func schedule(_ notifier: SystemPhaseCompletionNotifier, at deadline: Date, phase: Phase) async -> PhaseCompletionScheduleResult {
        await notifier.scheduleChain(
            [PhaseBoundary(phase: phase, sessionIndex: 1, phaseEnd: deadline)],
            cycleRules: CycleRules(sessionsPerCycle: TimerSettings.classicSessionsPerCycle),
            choices: PhaseNotificationChoices()
        )
    }

    private enum TestError: Error { case unavailable }
}

private extension SystemPhaseCompletionNotifier {
    func scheduleChain(_ boundaries: [PhaseBoundary]) async -> PhaseCompletionScheduleResult {
        await scheduleChain(
            boundaries,
            cycleRules: CycleRules(sessionsPerCycle: TimerSettings.classicSessionsPerCycle),
            choices: PhaseNotificationChoices()
        )
    }
}

nonisolated private final class FakeUserNotificationScheduling: UserNotificationScheduling {
    var status: UNAuthorizationStatus = .authorized
    var requestAuthorizationResult: Result<Bool, Error> = .success(true)
    var addResult: Result<Void, Error> = .success(())
    private(set) var requestAuthorizationCallCount = 0
    private(set) var addedRequests: [UNNotificationRequest] = []
    private(set) var removedIdentifiers: [[String]] = []

    func authorizationStatus() async -> UNAuthorizationStatus { status }
    func requestAuthorization() async throws -> Bool {
        requestAuthorizationCallCount += 1
        let granted = try requestAuthorizationResult.get()
        if granted { status = .authorized }
        return granted
    }
    func add(_ request: UNNotificationRequest) async throws {
        addedRequests.append(request)
        try addResult.get()
    }
    func removePendingNotificationRequests(withIdentifiers identifiers: [String]) {
        removedIdentifiers.append(identifiers)
    }
}
