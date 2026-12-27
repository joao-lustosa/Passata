//
//  PassataApp.swift
//  Passata
//
//  Created by João Vitor Leão Lustosa de Souza on 08/09/26.
//

import SwiftUI

@main
struct PassataApp: App {
    #if os(macOS)
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    #endif

    @State private var store: TimerSettingsStore
    @State private var engine: TimerEngine
    @State private var screenAwakeController: SystemScreenAwakeController

    init() {
        let store = TimerSettingsStore(persister: UserDefaultsSettingsStore())
        let feedback = SystemCompletionFeedback()
        #if canImport(ActivityKit) && !os(macOS) && !os(visionOS)
        let liveActivityController = LiveActivityController(publisher: SystemLiveActivityPublisher())
        let phaseCompletionController = PhaseCompletionController(notifier: SystemPhaseCompletionNotifier())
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
                theme: store.settings.colourTheme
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
            BackgroundRefreshScheduler.schedule(for: engine)
            #endif
        }

        store.onColourThemeChange = { [weak engine] theme in
            guard let engine else { return }
            liveActivityController.submit(
                phase: engine.phase,
                sessionIndex: engine.sessionIndex,
                sessionsPerCycle: engine.sessionsPerCycle,
                render: engine.currentRenderState,
                kind: .reanchored,
                continuesAutomatically: engine.cycleRules.continuesAutomatically(
                    after: engine.phase,
                    sessionIndex: engine.sessionIndex
                ),
                theme: theme
            )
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
        #endif

        #if os(macOS)
        // Keep completion and feedback running even when every window and popover is closed.
        Task { @MainActor in
            while !Task.isCancelled {
                do {
                    try await Task.sleep(for: .seconds(1))
                } catch {
                    return
                }
                engine.recomputeRemaining()
                engine.checkForCompletion()
            }
        }
        #endif

        #if canImport(ActivityKit) && !os(macOS) && !os(visionOS)
        // Benign race with a queued cold-launch .completed event, if any: every interleaving converges to the correct state, worst case one redundant update() call.
        Task {
            await liveActivityController.reconcileOnLaunch(
                phase: engine.phase,
                sessionIndex: engine.sessionIndex,
                sessionsPerCycle: engine.sessionsPerCycle,
                status: engine.status,
                render: engine.currentRenderState,
                theme: store.settings.colourTheme
            )
        }
        #endif

        _store = State(initialValue: store)
        _engine = State(initialValue: engine)
        _screenAwakeController = State(initialValue: SystemScreenAwakeController())
    }

    private var timerScreenContent: some View {
        TimerScreen(engine: engine, store: store, screenAwakeController: screenAwakeController)
            #if os(macOS)
            .frame(minWidth: 420, idealWidth: 500, minHeight: 620, idealHeight: 760)
            #endif
    }

    var body: some Scene {
        #if os(macOS)
        // Window, not WindowGroup: this app has exactly one meaningful window, and
        // openWindow(id:) against a Window scene brings the existing instance to the
        // front instead of spawning a duplicate the way it does for a WindowGroup id.
        Window("Passata", id: "main") {
            timerScreenContent
        }
        .windowStyle(.hiddenTitleBar)

        MenuBarExtra {
            MenuBarExtraContentView(
                engine: engine,
                theme: store.settings.colourTheme,
                motion: store.settings.backgroundMotion
            )
        } label: {
            MenuBarExtraContentView(
                engine: engine,
                theme: store.settings.colourTheme,
                motion: store.settings.backgroundMotion
            ).label
        }
        .menuBarExtraStyle(.window)
        #else
        WindowGroup(id: "main") {
            timerScreenContent
                .task {
                    // The scene's backgroundTask modifier registers the launch handler after App.init.
                    // Submit only once the scene content starts, after that registration is in place.
                    BackgroundRefreshScheduler.schedule(for: engine)
                }
        }
        #if os(iOS)
        .backgroundTask(.appRefresh(BackgroundRefreshScheduler.identifier)) {
            await MainActor.run { BackgroundRefreshScheduler.reconcile(engine) }
        }
        #endif
        #endif
    }
}
