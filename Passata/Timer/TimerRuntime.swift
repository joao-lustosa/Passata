#if os(iOS)
import UIKit
#endif

@MainActor
final class TimerRuntime {
    let store: TimerSettingsStore
    let engine: TimerEngine
    let phaseCompletionController: PhaseCompletionController

    #if canImport(ActivityKit) && !os(macOS) && !os(visionOS)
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
        let continuesAutomatically = engine.cycleRules.continuesAutomatically(
            after: engine.phase,
            sessionIndex: engine.sessionIndex
        )
        if engine.status != .complete || !continuesAutomatically {
            await liveActivityController.reconcileForBackgroundRefresh(
                phase: engine.phase,
                sessionIndex: engine.sessionIndex,
                sessionsPerCycle: engine.sessionsPerCycle,
                render: engine.currentRenderState,
                cycleRules: engine.cycleRules,
                upcomingBoundaries: engine.upcomingBoundaries
            )
        }
        await liveActivityController.flush()
        await phaseCompletionController.flush()
    }

    func reconcileActivitiesWhenAppBecomesActive() async {
        engine.recomputeRemaining()
        engine.checkForCompletion()
        let continuesAutomatically = engine.cycleRules.continuesAutomatically(
            after: engine.phase,
            sessionIndex: engine.sessionIndex
        )
        if engine.status == .complete, continuesAutomatically {
            await liveActivityController.flush()
            await phaseCompletionController.flush()
            return
        }
        await liveActivityController.reconcileWhenAppBecomesActive(
            phase: engine.phase,
            sessionIndex: engine.sessionIndex,
            sessionsPerCycle: engine.sessionsPerCycle,
            render: engine.currentRenderState,
            cycleRules: engine.cycleRules,
            upcomingBoundaries: engine.upcomingBoundaries
        )
        phaseCompletionController.submit(
            phase: engine.phase,
            sessionIndex: engine.sessionIndex,
            sessionsPerCycle: engine.sessionsPerCycle,
            render: engine.currentRenderState,
            kind: .reconciled,
            continuesAutomatically: continuesAutomatically,
            upcomingBoundaries: engine.upcomingBoundaries,
            cycleRules: engine.cycleRules,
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
        let feedback = SystemCompletionFeedback()
        #if canImport(ActivityKit) && !os(macOS) && !os(visionOS)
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

        engine.onStateChange = { [weak engine] phase, sessionIndex, render, kind in
            guard let engine else { return }
            let continuesAutomatically = engine.cycleRules.continuesAutomatically(
                after: phase,
                sessionIndex: sessionIndex
            )
            #if canImport(ActivityKit) && !os(macOS) && !os(visionOS)
            liveActivityController.submit(
                phase: phase,
                sessionIndex: sessionIndex,
                sessionsPerCycle: engine.sessionsPerCycle,
                render: render,
                kind: kind,
                continuesAutomatically: continuesAutomatically,
                cycleRules: engine.cycleRules,
                upcomingBoundaries: engine.upcomingBoundaries
            )
            #endif
            let upcomingBoundaries = engine.status == .running ? engine.upcomingBoundaries : []
            phaseCompletionController.submit(
                phase: phase,
                sessionIndex: sessionIndex,
                sessionsPerCycle: engine.sessionsPerCycle,
                render: render,
                kind: kind,
                continuesAutomatically: continuesAutomatically,
                upcomingBoundaries: upcomingBoundaries,
                cycleRules: engine.cycleRules,
                notificationChoices: store.settings.notificationChoices
            )
            #if os(iOS) && canImport(ActivityKit) && !os(visionOS)
            Self.keepActivityUpdatesRunningUntilQueuesFlush(
                liveActivityController: liveActivityController,
                phaseCompletionController: phaseCompletionController
            )
            #endif
            #if os(iOS)
            BackgroundRefreshScheduler.schedule(for: engine)
            #endif
        }

        switch engine.status {
        case .running:
            phaseCompletionController.submit(
                phase: engine.phase,
                sessionIndex: engine.sessionIndex,
                sessionsPerCycle: engine.sessionsPerCycle,
                render: engine.currentRenderState,
                kind: .started,
                continuesAutomatically: engine.cycleRules.continuesAutomatically(
                    after: engine.phase,
                    sessionIndex: engine.sessionIndex
                ),
                upcomingBoundaries: engine.upcomingBoundaries,
                cycleRules: engine.cycleRules,
                notificationChoices: store.settings.notificationChoices
            )
        case .idle, .paused:
            phaseCompletionController.submit(
                phase: engine.phase,
                sessionIndex: engine.sessionIndex,
                sessionsPerCycle: engine.sessionsPerCycle,
                render: engine.currentRenderState,
                kind: .reset,
                continuesAutomatically: engine.cycleRules.continuesAutomatically(
                    after: engine.phase,
                    sessionIndex: engine.sessionIndex
                ),
                upcomingBoundaries: [],
                cycleRules: engine.cycleRules,
                notificationChoices: store.settings.notificationChoices
            )
        case .complete where !engine.cycleRules.continuesAutomatically(
            after: engine.phase,
            sessionIndex: engine.sessionIndex
        ):
            phaseCompletionController.submit(
                phase: engine.phase,
                sessionIndex: engine.sessionIndex,
                sessionsPerCycle: engine.sessionsPerCycle,
                render: engine.currentRenderState,
                kind: .reset,
                continuesAutomatically: false,
                upcomingBoundaries: [],
                cycleRules: engine.cycleRules,
                notificationChoices: store.settings.notificationChoices
            )
        case .complete:
            break
        }

        #if canImport(ActivityKit) && !os(macOS) && !os(visionOS)
        liveActivityController.submitLaunchReconciliation(
            phase: engine.phase,
            sessionIndex: engine.sessionIndex,
            sessionsPerCycle: engine.sessionsPerCycle,
            status: engine.status,
            render: engine.currentRenderState,
            cycleRules: engine.cycleRules,
            upcomingBoundaries: engine.upcomingBoundaries
        )
        #endif
    }
}
