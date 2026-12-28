import Foundation
import UserNotifications

protocol PhaseCompletionNotifying {
    nonisolated func scheduleChain(
        _ boundaries: [PhaseBoundary],
        cycleRules: CycleRules,
        choices: PhaseNotificationChoices
    ) async
    nonisolated func cancelPending() async
}

extension PhaseCompletionNotifying {
    nonisolated func scheduleChain(_ boundaries: [PhaseBoundary]) async {
        await scheduleChain(
            boundaries,
            cycleRules: CycleRules(sessionsPerCycle: TimerSettings.classicSessionsPerCycle),
            choices: PhaseNotificationChoices()
        )
    }
}

nonisolated struct SystemPhaseCompletionNotifier: PhaseCompletionNotifying {
    private let notificationIdentifiers = (0..<16).map { "phase-completion-\($0)" }
    private let center: any UserNotificationScheduling

    nonisolated init(center: any UserNotificationScheduling = SystemUserNotificationCenter()) {
        self.center = center
    }

    func scheduleChain(
        _ boundaries: [PhaseBoundary],
        cycleRules: CycleRules,
        choices: PhaseNotificationChoices
    ) async {
        center.removePendingNotificationRequests(withIdentifiers: notificationIdentifiers)
        let selectedBoundaries = boundaries.filter { boundary in
            let kind = PhaseNotificationKind.forCompletedBoundary(boundary, cycleRules: cycleRules)
            return choices.isEnabled(for: kind)
        }
        guard !selectedBoundaries.isEmpty else { return }
        let status = await center.authorizationStatus()
        if status == .notDetermined {
            guard (try? await center.requestAuthorization()) == true else { return }
        } else if status == .denied {
            return
        }

        for (index, boundary) in selectedBoundaries.prefix(notificationIdentifiers.count).enumerated() {
            let content = UNMutableNotificationContent()
            let kind = PhaseNotificationKind.forCompletedBoundary(boundary, cycleRules: cycleRules)
            content.title = String(localized: Self.title(for: kind))
            content.body = String(localized: Self.body(for: kind))
            content.sound = .default

            let components = Calendar.current.dateComponents(
                [.year, .month, .day, .hour, .minute, .second],
                from: boundary.phaseEnd
            )
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            let request = UNNotificationRequest(
                identifier: notificationIdentifiers[index],
                content: content,
                trigger: trigger
            )
            try? await center.add(request)
        }
    }

    func cancelPending() async {
        center.removePendingNotificationRequests(withIdentifiers: notificationIdentifiers)
    }

    static func title(for kind: PhaseNotificationKind) -> LocalizedStringResource {
        switch kind {
        case .focus: "Focus session complete"
        case .breakCompletion: "Break complete"
        case .cycle: "Cycle complete"
        }
    }

    static func body(for kind: PhaseNotificationKind) -> LocalizedStringResource {
        switch kind {
        case .focus: "Time for a break."
        case .breakCompletion: "Ready for your next focus session."
        case .cycle: "Your cycle is complete. Take a moment before starting again."
        }
    }

    static func title(for phase: Phase) -> LocalizedStringResource {
        title(for: phase == .focus ? .focus : .breakCompletion)
    }

    static func body(for phase: Phase) -> LocalizedStringResource {
        body(for: phase == .focus ? .focus : .breakCompletion)
    }
}
