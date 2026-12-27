import SwiftUI

struct TimerScreen: View {
    let engine: TimerEngine
    let store: TimerSettingsStore
    let screenAwakeController: any ScreenAwakeControlling

    @State private var settingsOpen = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var nextPhaseDurationSeconds: Int {
        let nextPhase = engine.phase.next(
            sessionIndex: engine.sessionIndex,
            rules: engine.cycleRules
        ).phase
        return store.duration(for: nextPhase)
    }

    var body: some View {
        ZStack {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                ZStack {
                    GeometryReader { geometry in
                        let landscape = geometry.size.height < 480 && geometry.size.width > geometry.size.height
                        ViewThatFits(in: .vertical) {
                            timerContent(landscape: landscape)
                            ScrollView {
                                timerContent(landscape: landscape)
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .accessibilityHidden(engine.status == .complete)
                    .opacity(engine.status == .complete ? 0 : 1)
                    .allowsHitTesting(engine.status != .complete)

                    if engine.status == .complete {
                        CompletionOverlayView(
                            phase: engine.phase,
                            sessionIndex: engine.sessionIndex,
                            cycleRules: engine.cycleRules,
                            theme: store.settings.colourTheme,
                            nextPhaseDurationSeconds: nextPhaseDurationSeconds,
                            isAutoAdvancePending: engine.isAutoAdvancePending,
                            onStartNext: engine.onStartNext,
                            onSkipBreak: engine.skipUpcomingBreak,
                            onDoneForNow: engine.onSkip
                        )
                        .transition(.opacity)
                        .zIndex(1)
                    }
                }
                .animation(PassataMotion.phaseChange(reduceMotion: reduceMotion), value: engine.status == .complete)
                .animation(PassataMotion.phaseChange(reduceMotion: reduceMotion), value: engine.phase)
                .onChange(of: context.date) { _, _ in
                    engine.recomputeRemaining()
                    engine.checkForCompletion()
                }
            }
        }
        .backgroundPreferenceValue(PrimaryControlCenterPreferenceKey.self) { anchor in
            GeometryReader { geometry in
                LivingBackgroundView(
                    phase: engine.phase,
                    theme: store.settings.colourTheme,
                    motion: store.settings.backgroundMotion,
                    timerIsRunning: engine.status == .running,
                    transitionOrigin: anchor.map { geometry[$0] }
                )
            }
            .ignoresSafeArea()
        }
        .onAppear {
            updateScreenAwakeState()
            if scenePhase == .active {
                engine.checkForCompletion()
            }
        }
        .onChange(of: scenePhase) { _, newPhase in
            updateScreenAwakeState()
            if newPhase == .active {
                engine.checkForCompletion()
            }
        }
        .onChange(of: engine.status) { _, _ in updateScreenAwakeState() }
        .onChange(of: store.settings.keepScreenAwake) { _, _ in updateScreenAwakeState() }
        .onDisappear { screenAwakeController.setScreenAwake(false) }
        #if os(iOS)
        .sensoryFeedback(.impact(weight: .light), trigger: engine.controlFeedbackToken) { _, _ in
            store.settings.hapticsOn
        }
        #endif
        .sheet(isPresented: $settingsOpen) {
            SettingsSheetView(store: store) {
                settingsOpen = false
            }
            #if os(iOS)
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
            .presentationCornerRadius(32)
            #endif
            .presentationBackground(PassataPalette.colours(for: engine.phase, theme: store.settings.colourTheme).background)
        }
    }

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private func updateScreenAwakeState() {
        screenAwakeController.setScreenAwake(
            ScreenAwakeRule.shouldKeepAwake(
                settingEnabled: store.settings.keepScreenAwake,
                status: engine.status,
                timerWindowVisible: scenePhase == .active
            )
        )
    }

    private func timerContent(landscape: Bool) -> some View {
        VStack(spacing: 16) {
            TopBarView { settingsOpen = true }
                #if os(macOS)
                .padding(.top, 32)
                #endif
            timerLayout(landscape: landscape)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
        .frame(maxWidth: landscape ? 728 : 480)
    }

    private func timerLayout(landscape: Bool) -> some View {
        let layout = landscape ? AnyLayout(HStackLayout(spacing: 16)) : AnyLayout(VStackLayout(spacing: 20))
        let maximumRingDiameter: CGFloat = {
            #if os(macOS)
            352
            #else
            332
            #endif
        }()

        return layout {
            if !landscape {
                Spacer(minLength: 0)
            }
            VStack(spacing: 12) {
                TimerPhaseHeaderView(
                    phase: engine.phase,
                    sessionIndex: engine.sessionIndex,
                    sessionsPerCycle: engine.sessionsPerCycle,
                    theme: store.settings.colourTheme
                )
                ProgressRingView(
                    engine: engine,
                    theme: store.settings.colourTheme,
                    showsHintInsideRing: !dynamicTypeSize.isAccessibilitySize
                )
                .frame(minWidth: 160, maxWidth: maximumRingDiameter, minHeight: 160, idealHeight: 160, maxHeight: maximumRingDiameter)
                if dynamicTypeSize.isAccessibilitySize {
                    TimerHintView(phase: engine.phase, status: engine.status)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.center)
                }
            }
            if !landscape {
                Spacer(minLength: 0)
            }
            VStack(spacing: landscape ? 16 : 32) {
                SessionDotsView(
                    phase: engine.phase,
                    sessionIndex: engine.sessionIndex,
                    sessionsPerCycle: engine.sessionsPerCycle
                )
                ControlsBarView(engine: engine, theme: store.settings.colourTheme)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: 328)
        }
    }
}
