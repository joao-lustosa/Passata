import SwiftUI

struct ControlsBarView: View {
    let engine: TimerEngine
    let theme: ColourTheme

    @State private var isShowingRestartCycleConfirmation = false
    @Namespace private var controlGlassNamespace

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var primaryLabel: String {
        ResetControlRule.primaryLabel(for: engine.status)
    }

    private var resetAction: ResetControlAction {
        ResetControlRule.action(for: engine.phase, sessionIndex: engine.sessionIndex, status: engine.status)
    }

    private var primaryIcon: String {
        engine.status == .running ? "pause.fill" : "play.fill"
    }

    private var showsResetAndSkip: Bool {
        TimerControlVisibility.showsResetAndSkip(
            phase: engine.phase,
            sessionIndex: engine.sessionIndex,
            status: engine.status
        )
    }

    var body: some View {
        GlassEffectContainer(spacing: 12) {
            if showsResetAndSkip {
                Group {
                    if dynamicTypeSize.isAccessibilitySize {
                        VStack(spacing: 16) {
                            primaryButton
                            HStack(spacing: 24) {
                                resetButton
                                skipButton
                            }
                        }
                    } else {
                        HStack(spacing: 12) {
                            resetButton
                            Spacer(minLength: 0)
                            primaryButton
                            Spacer(minLength: 0)
                            skipButton
                        }
                        .frame(maxWidth: 328)
                    }
                }
            } else {
                primaryButton
            }
        }
        .environment(\.colorScheme, .dark)
        .animation(
            reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.42, dampingFraction: 0.78),
            value: showsResetAndSkip
        )
        .buttonStyle(.plain)
        .alert("Restart cycle?", isPresented: $isShowingRestartCycleConfirmation) {
            Button("Restart Cycle", role: .destructive) { engine.restartCycle() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your progress in this cycle will be lost.")
        }
    }

    private var primaryButton: some View {
        Button(action: engine.togglePrimary) {
            Image(systemName: primaryIcon)
                .font(.system(size: 34, weight: .semibold))
                .foregroundStyle(
                    engine.status == .paused
                        ? PassataPalette.colours(for: engine.phase, theme: theme).background
                        : .white
                )
                .frame(width: 92, height: 92)
                .contentShape(Circle())
                .glassEffect(
                    engine.status == .paused
                        ? .regular.tint(.white).interactive()
                        : .regular.interactive(),
                    in: Circle()
                )
                .glassEffectID("primary", in: controlGlassNamespace)
        }
        .buttonStyle(.plain)
        .disabled(engine.status == .complete)
        .opacity(engine.status == .complete ? 0.35 : 1)
        .passataMacHoverFeedback()
        .accessibilityLabel(primaryLabel)
        .anchorPreference(key: PrimaryControlCenterPreferenceKey.self, value: .center) { $0 }
    }

    private var resetButton: some View {
        Button {
            resetAction.perform(on: engine)
        } label: {
            Image(systemName: "arrow.counterclockwise")
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(.white)
                .frame(width: 56, height: 56)
                .contentShape(Circle())
                .glassEffect(.regular.interactive(), in: Circle())
                .glassEffectID("reset", in: controlGlassNamespace)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Reset")
        .disabled(resetAction == .disabled)
        .opacity(resetAction == .disabled ? 0.35 : 1)
        .accessibilityHint(ResetControlRule.accessibilityHint(for: resetAction))
        .accessibilityAction(named: Text("Restart Cycle"), requestRestartCycle)
        .contextMenu {
            Button("Restart Cycle", systemImage: "arrow.counterclockwise", action: requestRestartCycle)
        }
        #if os(iOS)
        .accessibilityShowsLargeContentViewer {
            Label("Reset", systemImage: "arrow.counterclockwise")
        }
        #endif
        .passataMacHoverFeedback()
    }

    private var skipButton: some View {
        Button(action: engine.onSkip) {
            Image(systemName: "forward.fill")
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(.white)
                .frame(width: 56, height: 56)
                .contentShape(Circle())
                .glassEffect(.regular.interactive(), in: Circle())
                .glassEffectID("skip", in: controlGlassNamespace)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Skip")
        .disabled(engine.status == .complete)
        .opacity(engine.status == .complete ? 0.35 : 1)
        #if os(iOS)
        .accessibilityShowsLargeContentViewer {
            Label("Skip", systemImage: "forward.fill")
        }
        #endif
        .passataMacHoverFeedback()
    }

    private func requestRestartCycle() {
        if ResetControlRule.requiresRestartCycleConfirmation(for: engine.status) {
            isShowingRestartCycleConfirmation = true
        } else {
            engine.restartCycle()
        }
    }
}

struct PrimaryControlCenterPreferenceKey: PreferenceKey {
    static let defaultValue: Anchor<CGPoint>? = nil

    static func reduce(value: inout Anchor<CGPoint>?, nextValue: () -> Anchor<CGPoint>?) {
        value = nextValue() ?? value
    }
}
