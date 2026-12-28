#if os(iOS)
import AVFoundation
import UIKit
#endif
import Foundation

#if os(iOS)
@MainActor
private final class ActivityFlushBackgroundTask {
    private var identifier: UIBackgroundTaskIdentifier = .invalid

    func begin() {
        // UIKit may expire the task before the event queues finish flushing.
        identifier = UIApplication.shared.beginBackgroundTask(withName: "Finish Passata activity updates") { [weak self] in
            self?.end()
        }
    }

    func end() {
        guard identifier != .invalid else { return }
        let identifierToEnd = identifier
        identifier = .invalid
        UIApplication.shared.endBackgroundTask(identifierToEnd)
    }
}
#endif

@MainActor
final class TimerRuntime {
    let store: TimerSettingsStore
    let engine: TimerEngine
    let phaseCompletionController: PhaseCompletionController

    #if canImport(ActivityKit) && !os(macOS)
    let liveActivityController: LiveActivityController

    var liveActivityCommands: LiveActivityCommands {
        LiveActivityCommands { [weak self] command, phaseIdentifier, sessionIndex in
            guard let self, let phase = Phase(rawValue: phaseIdentifier) else { return }
            await self.performCardCommand(command, phase: phase, sessionIndex: sessionIndex)
        }
    }

    private func performCardCommand(_ command: TimerCardCommand, phase: Phase, sessionIndex: Int) async {
        engine.performCardCommand(command, expectedPhase: phase, expectedSession: sessionIndex)
        await liveActivityController.flush()
        await phaseCompletionController.flush()
    }

    func reconcileBackgroundRefresh() async {
        BackgroundRefreshScheduler.reconcile(engine)
        let state = engine.syncState
        if engine.status != .complete || !state.continuesAutomatically {
            await liveActivityController.reconcileForBackgroundRefresh(state: state)
        }
        await liveActivityController.flush()
        await phaseCompletionController.flush()
    }

    func reconcileActivitiesWhenAppBecomesActive() async {
        await TimerRuntimeActivationReconciliation.run(
            engine: engine,
            reconcileLiveActivity: { state in
                await liveActivityController.reconcileWhenAppBecomesActive(state: state)
            },
            submitNotifications: { state in
                phaseCompletionController.submit(
                    state: state,
                    kind: .reconciled,
                    notificationChoices: store.settings.notificationChoices
                )
            },
            flushLiveActivities: { await liveActivityController.flush() },
            flushNotifications: { await phaseCompletionController.flush() }
        )
    }

    private static func keepActivityUpdatesRunningUntilQueuesFlush(
        liveActivityController: LiveActivityController,
        phaseCompletionController: PhaseCompletionController
    ) {
        let backgroundTask = ActivityFlushBackgroundTask()
        backgroundTask.begin()
        Task { @MainActor in
            await liveActivityController.flush()
            await phaseCompletionController.flush()
            backgroundTask.end()
        }
    }
    #endif

    init() {
        let store = TimerSettingsStore(
            persister: UserDefaultsJSONStore<TimerSettings>(defaults: .standard, key: "app.passata.timer-settings")
        )
        let phaseCompletionController = PhaseCompletionController(notifier: SystemPhaseCompletionNotifier())
        #if os(iOS)
        let chimePlayer = SystemCompletionChimePlayer()
        let feedback = SystemCompletionFeedback { category in
            do {
                try AVAudioSession.sharedInstance().setCategory(category)
                chimePlayer.play()
            } catch {
                // Audio-session failures must not interrupt timer completion.
            }
        }
        #else
        let feedback = SystemCompletionFeedback()
        #endif
        #if canImport(ActivityKit) && !os(macOS)
        let liveActivityController = LiveActivityController(publisher: SystemLiveActivityPublisher())
        self.liveActivityController = liveActivityController
        #endif
        let engine = TimerEngine(
            durationProvider: store,
            dateProvider: SystemDateProvider(),
            persister: UserDefaultsJSONStore<TimerSnapshot>(defaults: .standard, key: "app.passata.timer-state"),
            onPhaseCompleted: { [store] in
                feedback.play(
                    soundOn: store.settings.soundOn,
                    hapticsOn: store.settings.hapticsOn,
                    respectSilentMode: store.settings.respectSilentMode
                )
            }
        )
        self.store = store
        self.engine = engine
        self.phaseCompletionController = phaseCompletionController
        store.engine = engine
        store.onNotificationChoicesChanged = { choices in
            phaseCompletionController.updateNotificationChoices(choices)
        }

        engine.onStateChange = { [weak engine] state, kind in
            guard let engine else { return }
            #if canImport(ActivityKit) && !os(macOS)
            liveActivityController.submit(state: state, kind: kind)
            #endif
            phaseCompletionController.submit(
                state: state,
                kind: kind,
                notificationChoices: store.settings.notificationChoices
            )
            #if os(iOS) && canImport(ActivityKit)
            Self.keepActivityUpdatesRunningUntilQueuesFlush(
                liveActivityController: liveActivityController,
                phaseCompletionController: phaseCompletionController
            )
            #endif
            #if os(iOS)
            BackgroundRefreshScheduler.schedule(for: engine)
            #endif
        }

        let state = engine.syncState
        let launchKind: TimerEngine.TransitionKind? = switch engine.status {
        case .running:
            .started
        case .idle, .paused:
            .reset
        case .complete where !state.continuesAutomatically:
            .reset
        case .complete:
            nil
        }
        if let launchKind {
            phaseCompletionController.submit(
                state: state,
                kind: launchKind,
                notificationChoices: store.settings.notificationChoices
            )
        }

        #if canImport(ActivityKit) && !os(macOS)
        liveActivityController.submitLaunchReconciliation(state: state)
        #endif
    }
}

@MainActor
enum TimerRuntimeActivationReconciliation {
    static func run(
        engine: TimerEngine,
        reconcileLiveActivity: (TimerSyncState) async -> Void,
        submitNotifications: (TimerSyncState) -> Void,
        flushLiveActivities: () async -> Void,
        flushNotifications: () async -> Void
    ) async {
        engine.refresh()
        let state = engine.syncState
        if engine.status == .complete, state.continuesAutomatically {
            await flushLiveActivities()
            await flushNotifications()
            return
        }

        await reconcileLiveActivity(state)
        // Read the state again: the timer may have changed during the wait.
        submitNotifications(engine.syncState)
        await flushLiveActivities()
        await flushNotifications()
    }
}
