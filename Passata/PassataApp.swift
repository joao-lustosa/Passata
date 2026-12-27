//
//  PassataApp.swift
//  Passata
//
//  Created by João Vitor Leão Lustosa de Souza on 08/09/26.
//

import SwiftUI

#if canImport(AppIntents) && canImport(ActivityKit) && !os(macOS) && !os(visionOS)
import AppIntents
#endif

@main
struct PassataApp: App {
    #if os(macOS)
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    #endif

    @State private var runtime: TimerRuntime
    @State private var screenAwakeController: SystemScreenAwakeController

    private var store: TimerSettingsStore { runtime.store }
    private var engine: TimerEngine { runtime.engine }

    init() {
        let runtime = TimerRuntime()

        #if canImport(AppIntents) && canImport(ActivityKit) && !os(macOS) && !os(visionOS)
        let liveActivityCommands = runtime.liveActivityCommands
        AppDependencyManager.shared.add(dependency: liveActivityCommands)
        #endif

        #if os(macOS)
        // Keep completion and feedback running even when every window and popover is closed.
        let engine = runtime.engine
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

        _runtime = State(initialValue: runtime)
        _screenAwakeController = State(initialValue: SystemScreenAwakeController())
    }

    private var timerScreen: TimerScreen {
        #if os(iOS)
        return TimerScreen(
            engine: engine,
            store: store,
            screenAwakeController: screenAwakeController,
            onSceneBecameActive: {
                Task { await runtime.reconcileActivitiesWhenAppBecomesActive() }
            }
        )
        #else
        return TimerScreen(engine: engine, store: store, screenAwakeController: screenAwakeController)
        #endif
    }

    private var timerScreenContent: some View {
        #if os(macOS)
        timerScreen
            .frame(minWidth: 420, idealWidth: 500, minHeight: 620, idealHeight: 760)
        #else
        timerScreen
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
                motion: store.settings.backgroundMotion
            )
        } label: {
            MenuBarExtraContentView(
                engine: engine,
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
            await runtime.reconcileBackgroundRefresh()
        }
        #endif
        #endif
    }
}
