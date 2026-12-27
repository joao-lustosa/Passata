import ActivityKit
import Foundation

protocol LiveActivityPublishing {
    nonisolated func hasActiveActivity() async -> Bool
    nonisolated func request(_ content: PassataActivityAttributes.ContentState, staleDate: Date?) throws
    nonisolated func update(_ content: PassataActivityAttributes.ContentState, staleDate: Date?) async
    nonisolated func end(_ content: PassataActivityAttributes.ContentState?, dismissalPolicy: ActivityUIDismissalPolicy) async
}

extension LiveActivityPublishing {
    nonisolated func endImmediately(_ content: PassataActivityAttributes.ContentState?) async {
        await end(content, dismissalPolicy: .immediate)
    }
}

// ActivityKit's async update/end APIs import as @concurrent although Activity lacks Sendable.
// This bridges that SDK annotation gap. Passata sends publisher operations through one
// LiveActivityController event consumer, so each activity is accessed serially here. Revisit
// this conformance if ActivityKit ships Sendable itself.
extension Activity: @retroactive @unchecked Sendable {}

nonisolated final class SystemLiveActivityPublisher: LiveActivityPublishing {
    nonisolated init() {}

    func hasActiveActivity() async -> Bool {
        currentActivity != nil
    }

    func request(_ content: PassataActivityAttributes.ContentState, staleDate: Date?) throws {
        _ = try Activity<PassataActivityAttributes>.request(
            attributes: PassataActivityAttributes(),
            content: ActivityContent(state: content, staleDate: staleDate)
        )
    }

    func update(_ content: PassataActivityAttributes.ContentState, staleDate: Date?) async {
        guard let activity = currentActivity else { return }
        await activity.update(ActivityContent(state: content, staleDate: staleDate))
    }

    func end(_ content: PassataActivityAttributes.ContentState?, dismissalPolicy: ActivityUIDismissalPolicy) async {
        guard let activity = currentActivity else { return }
        await activity.end(
            content.map { ActivityContent(state: $0, staleDate: nil) },
            dismissalPolicy: dismissalPolicy
        )
    }

    private var currentActivity: Activity<PassataActivityAttributes>? {
        Activity<PassataActivityAttributes>.activities.first { activity in
            activity.activityState == .active || activity.activityState == .stale
        }
    }
}
