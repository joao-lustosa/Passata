#if os(iOS)
import UIKit
#endif

@MainActor
final class TimerRuntime {
    let store: TimerSettingsStore
    let engine: TimerEngine

    #if canImport(ActivityKit) && !os(macOS) && !os(visionOS)
    let liveActivityController: LiveActivityController
    let phaseCompletionController: PhaseCompletionController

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
            await liveActivityController.reconcileOnLaunch(
                phase: engine.phase,
                sessionIndex: engine.sessionIndex,
                sessionsPerCycle: engine.sessionsPerCycle,
                status: engine.status,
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
            upcomingBoundaries: engine.upcomingBoundaries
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
        let feedback = SystemCompletionFeedback()
        #if canImport(ActivityKit) && !os(macOS) && !os(visionOS)
        let liveActivityController = LiveActivityController(publisher: SystemLiveActivityPublisher())
        let phaseCompletionController = PhaseCompletionController(notifier: SystemPhaseCompletionNotifier())
        self.liveActivityController = liveActivityController
        self.phaseCompletionController = phaseCompletionController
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
        store.engine = engine

        #if canImport(ActivityKit) && !os(macOS) && !os(visionOS)
        engine.onStateChange = { [weak engine] phase, sessionIndex, render, kind in
            guard let engine else { return }
            let continuesAutomatically = engine.cycleRules.continuesAutomatically(
                after: phase,
                sessionIndex: sessionIndex
            )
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
            let upcomingBoundaries = engine.status == .running ? engine.upcomingBoundaries : []
            phaseCompletionController.submit(
                phase: phase,
                sessionIndex: sessionIndex,
                sessionsPerCycle: engine.sessionsPerCycle,
                render: render,
                kind: kind,
                continuesAutomatically: continuesAutomatically,
                upcomingBoundaries: upcomingBoundaries
            )
            #if os(iOS)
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
                upcomingBoundaries: engine.upcomingBoundaries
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
                upcomingBoundaries: []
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
                upcomingBoundaries: []
            )
        case .complete:
            break
        }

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
