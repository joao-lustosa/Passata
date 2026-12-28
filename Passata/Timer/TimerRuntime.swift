#if os(iOS)
import AVFoundation
import UIKit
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
        engine.recomputeRemaining()
        engine.checkForCompletion()
        let state = engine.syncState
        if engine.status == .complete, state.continuesAutomatically {
            await liveActivityController.flush()
            await phaseCompletionController.flush()
            return
        }
        await liveActivityController.reconcileWhenAppBecomesActive(state: state)
        // TimerRuntime owns concrete controllers, so testing this interleaving needs a broader injection seam.
        phaseCompletionController.submit(
            state: engine.syncState,
            kind: .reconciled,
            notificationChoices: store.settings.notificationChoices
        )
        await liveActivityController.flush()
        await phaseCompletionController.flush()
    }

    private static func keepActivityUpdatesRunningUntilQueuesFlush(
        liveActivityController: LiveActivityController,
        phaseCompletionController: PhaseCompletionController
    ) {
        let backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "Finish Passata activity updates")
        Task { @MainActor in
            await liveActivityController.flush()
            await phaseCompletionController.flush()
            UIApplication.shared.endBackgroundTask(backgroundTask)
        }
    }
    #endif

    init() {
        let store = TimerSettingsStore(persister: UserDefaultsSettingsStore())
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
            persister: UserDefaultsTimerStateStore(),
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
        switch engine.status {
        case .running:
            phaseCompletionController.submit(
                state: state,
                kind: .started,
                notificationChoices: store.settings.notificationChoices
            )
        case .idle, .paused:
            phaseCompletionController.submit(
                state: state,
                kind: .reset,
                notificationChoices: store.settings.notificationChoices
            )
        case .complete where !engine.cycleRules.continuesAutomatically(
            after: engine.phase,
            sessionIndex: engine.sessionIndex
        ):
            phaseCompletionController.submit(
                state: state,
                kind: .reset,
                notificationChoices: store.settings.notificationChoices
            )
        case .complete:
            break
        }

        #if canImport(ActivityKit) && !os(macOS)
        liveActivityController.submitLaunchReconciliation(state: state)
        #endif
    }
}
