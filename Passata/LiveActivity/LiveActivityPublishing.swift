import ActivityKit
import Foundation

#if DEBUG
import SwiftUI
#endif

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

nonisolated final class SystemLiveActivityPublisher: LiveActivityPublishing {
    private let lock = NSLock()
    private var currentActivity: Activity<PassataActivityAttributes>?

    nonisolated init() {}

    func hasActiveActivity() async -> Bool {
        guard let found = Activity<PassataActivityAttributes>.activities.first else { return false }
        lock.withLock { currentActivity = found }
        return true
    }

    func request(_ content: PassataActivityAttributes.ContentState, staleDate: Date?) throws {
        let activity = try Activity<PassataActivityAttributes>.request(
            attributes: PassataActivityAttributes(),
            content: ActivityContent(state: content, staleDate: staleDate)
        )
        lock.withLock { currentActivity = activity }
    }

    func update(_ content: PassataActivityAttributes.ContentState, staleDate: Date?) async {
        let activity = lock.withLock { currentActivity }
        await activity?.update(ActivityContent(state: content, staleDate: staleDate))
    }

    func end(_ content: PassataActivityAttributes.ContentState?, dismissalPolicy: ActivityUIDismissalPolicy) async {
        let activity = lock.withLock { currentActivity }
        await activity?.end(
            content.map { ActivityContent(state: $0, staleDate: nil) },
            dismissalPolicy: dismissalPolicy
        )
        lock.withLock { currentActivity = nil }
    }
}

#if DEBUG
// This probe replaces normal Live Activity publishing in this throwaway build.
enum ScheduledLiveActivitySpikeConfiguration {
    static var isEnabled: Bool { true }
}

@MainActor @Observable
final class ScheduledLiveActivitySpike {
    var log = ScheduledLiveActivitySpikeLog.text
    var busy = false

    func record(_ message: String) {
        ScheduledLiveActivitySpikeLog.record(message)
        reloadLog()
    }

    func reloadLog() {
        log = ScheduledLiveActivitySpikeLog.text
    }

    func snapshot() {
        let activities = Activity<PassataActivityAttributes>.activities
        record("snapshot: Live Activities enabled=\(ActivityAuthorizationInfo().areActivitiesEnabled), cards=\(activities.count)")
        for activity in activities {
            let state = activity.content.state.displayed(isStale: false)
            record("card \(activity.id): \(activity.activityState), \(state.phase.displayName), relevance=\(activity.content.relevanceScore)")
        }
    }

    func startChain() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        await ScheduledLiveActivitySpikeRouter.startChain()
        snapshot()
    }

    func bookUntilRefused() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        await ScheduledLiveActivitySpikeRouter.bookUntilRefused()
        snapshot()
    }

    func clearAll() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        await ScheduledLiveActivitySpikeRouter.clearAll()
        snapshot()
    }
}

struct ScheduledLiveActivitySpikeView: View {
    @State private var probe = ScheduledLiveActivitySpike()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack {
            Form {
                Section("Start the 8-minute chain") {
                    Button("Start chain") {
                        Task { await probe.startChain() }
                    }
                    .disabled(probe.busy)
                    Text("Ends existing spike cards. Books four cards: Focus 1 → Short Break, Focus 2 → Short Break, Focus 3 → Short Break, and Focus 4 → Long Break. Each phase lasts one minute; cards start now, then at +2, +4 and +6 minutes. Every scheduled alert uses the silent sound.")
                }

                Section("Find the Live Activity limit") {
                    Button("Book until refused") {
                        Task { await probe.bookUntilRefused() }
                    }
                    .disabled(probe.busy)
                    Text("Ends existing spike cards, then asks iOS for up to 24 two-phase cards. The log records each accepted card and the first refusal.")
                }

                Section("Live Activity controls") {
                    Text("On an active card: Pause freezes its countdown and cancels pending cards. Resume continues the saved time and books replacement cards. Skip starts the next phase now and replaces the remaining cards. Each tap is logged.")
                }

                Section("Clear the test") {
                    Button("End all spike cards now", role: .destructive) {
                        Task { await probe.clearAll() }
                    }
                    .disabled(probe.busy)
                    Text("Ends active and pending spike cards immediately. Use this before removing the probe build.")
                }

                Section("Launch and wake log — Documents/issue-28-live-activity-chain.log") {
                    ScrollView {
                        Text(probe.log.isEmpty ? "No log entries yet." : probe.log)
                            .font(.system(size: 13, design: .monospaced))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(minHeight: 180)
                    Button("Refresh log and card states") {
                        probe.reloadLog()
                        probe.snapshot()
                    }
                }
            }
            .navigationTitle("Live Activity chain test")
            .task {
                probe.record("app wake-up: probe screen became active")
                probe.snapshot()
            }
            .onChange(of: scenePhase) { _, phase in
                guard phase == .active else { return }
                probe.record("app wake-up: scene became active")
                probe.snapshot()
            }
        }
    }
}
#endif
