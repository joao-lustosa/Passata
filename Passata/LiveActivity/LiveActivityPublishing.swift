import ActivityKit
import Foundation

protocol LiveActivityPublishing {
    nonisolated func activities() async -> [LiveActivityActivitySnapshot]
    nonisolated func request(_ card: LiveActivityCardPlan) throws -> String
    nonisolated func update(
        activityID: String,
        card: LiveActivityCardPlan,
        alertPhase: Phase?
    ) async -> Bool
    nonisolated func end(activityID: String) async
}

extension LiveActivityPublishing {
    nonisolated func endImmediately(activityID: String) async {
        await end(activityID: activityID)
    }
}

// ActivityKit's async update/end APIs import as @concurrent although Activity lacks Sendable.
// This bridges that SDK annotation gap. Revisit if ActivityKit ships Sendable itself.
extension Activity: @retroactive @unchecked Sendable {}

nonisolated final class SystemLiveActivityPublisher: LiveActivityPublishing {
    private static let silentSoundName = "PassataSilent.caf"

    nonisolated init() {}

    func activities() async -> [LiveActivityActivitySnapshot] {
        Activity<PassataActivityAttributes>.activities.compactMap { activity in
            let lifecycle: PlannedActivityLifecycle
            switch activity.activityState {
            case .active: lifecycle = .active
            case .stale: lifecycle = .stale
            case .pending: lifecycle = .pending
            case .ended, .dismissed: return nil
            @unknown default: return nil
            }
            return LiveActivityActivitySnapshot(
                id: activity.id,
                lifecycle: lifecycle,
                card: Self.plan(from: activity.content)
            )
        }
    }

    func request(_ card: LiveActivityCardPlan) throws -> String {
        do {
            let activity: Activity<PassataActivityAttributes>
            if card.relevanceDate > .now {
                activity = try Activity<PassataActivityAttributes>.request(
                    attributes: PassataActivityAttributes(),
                    content: Self.content(for: card),
                    style: .standard,
                    alertConfiguration: Self.alert(for: card.alertPhase ?? card.phase),
                    start: card.relevanceDate
                )
            } else {
                activity = try Activity<PassataActivityAttributes>.request(
                    attributes: PassataActivityAttributes(),
                    content: Self.content(for: card)
                )
            }
            return activity.id
        } catch let error as ActivityAuthorizationError {
            guard error == .targetMaximumExceeded || error == .globalMaximumExceeded else { throw error }
            throw LiveActivityBookingRefusal.capacityLimit
        }
    }

    func update(activityID: String, card: LiveActivityCardPlan, alertPhase: Phase?) async -> Bool {
        guard let activity = activity(withID: activityID) else { return false }
        if let alertPhase {
            await activity.update(
                Self.content(for: card),
                alertConfiguration: Self.alert(for: alertPhase)
            )
        } else {
            await activity.update(Self.content(for: card))
        }
        return true
    }

    func end(activityID: String) async {
        guard let activity = activity(withID: activityID) else { return }
        await activity.end(nil, dismissalPolicy: .immediate)
    }

    private func activity(withID id: String) -> Activity<PassataActivityAttributes>? {
        Activity<PassataActivityAttributes>.activities.first { $0.id == id }
    }

    private static func content(for card: LiveActivityCardPlan) -> ActivityContent<PassataActivityAttributes.ContentState> {
        ActivityContent(
            state: PassataActivityAttributes.ContentState(
                phase: card.phase,
                sessionIndex: card.sessionIndex,
                sessionsPerCycle: card.sessionsPerCycle,
                render: card.render,
                followUp: card.followUp
            ),
            staleDate: card.staleDate,
            relevanceScore: card.relevanceDate.timeIntervalSince1970
        )
    }

    private static func alert(for phase: Phase) -> AlertConfiguration {
        AlertConfiguration(
            title: SystemPhaseCompletionNotifier.title(for: phase),
            body: SystemPhaseCompletionNotifier.body(for: phase),
            sound: .named(silentSoundName)
        )
    }

    private static func plan(
        from content: ActivityContent<PassataActivityAttributes.ContentState>
    ) -> LiveActivityCardPlan {
        LiveActivityCardPlan(
            phase: content.state.phase,
            sessionIndex: content.state.sessionIndex,
            sessionsPerCycle: content.state.sessionsPerCycle,
            render: content.state.render,
            followUp: content.state.followUp,
            relevanceDate: Date(timeIntervalSince1970: content.relevanceScore)
        )
    }
}
