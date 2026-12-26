import SwiftUI

struct TimerScreen: View {
    let engine: TimerEngine
    let store: TimerSettingsStore

    @State private var settingsOpen = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            LivingBackgroundView(
                phase: engine.phase,
                theme: .tomato,
                motion: .full,
                timerIsRunning: engine.status == .running
            )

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

                    if engine.status == .complete {
                        CompletionOverlayView(
                            phase: engine.phase,
                            sessionIndex: engine.sessionIndex,
                            sessionsPerCycle: engine.sessionsPerCycle,
                            autoStartNext: engine.autoStartNext,
                            onStartNext: engine.onStartNext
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
        .onAppear {
            if scenePhase == .active {
                engine.checkForCompletion()
            }
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                engine.checkForCompletion()
            }
        }
        .sheet(isPresented: $settingsOpen) {
            SettingsSheetView(store: store) {
                settingsOpen = false
            }
            #if os(iOS)
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
            .presentationCornerRadius(32)
            #endif
            .presentationBackground(PassataPalette.background)
        }
    }

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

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
        return layout {
            if !landscape {
                Spacer(minLength: 0)
            }
            ProgressRingView(engine: engine, showsCaption: !dynamicTypeSize.isAccessibilitySize)
                .frame(minWidth: 160, maxWidth: 312, minHeight: 160, idealHeight: 160, maxHeight: 312)
            if !landscape {
                Spacer(minLength: 0)
            }
            VStack(spacing: landscape ? 16 : 32) {
                if dynamicTypeSize.isAccessibilitySize {
                    PhaseCaptionView(engine: engine)
                        .fixedSize(horizontal: false, vertical: true)
                }
                SessionDotsView(
                    phase: engine.phase,
                    sessionIndex: engine.sessionIndex,
                    sessionsPerCycle: engine.sessionsPerCycle
                )
                ControlsBarView(engine: engine)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: 328)
        }
    }
}
