import SwiftUI

struct ControlsBarView: View {
    let engine: TimerEngine

    @Namespace private var controlGlassNamespace

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var primaryLabel: String {
        ResetControlRule.primaryLabel(for: engine.status)
    }

    private var primaryIcon: String {
        engine.status == .running ? "pause.fill" : "play.fill"
    }

    private var showsResetAndSkip: Bool {
        ResetControlRule.showsResetAndSkip(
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
    }

    private var primaryButton: some View {
        TimerControlButton(
            symbol: primaryIcon,
            label: Text(verbatim: primaryLabel),
            isEnabled: engine.status != .complete,
            glassID: "primary",
            namespace: controlGlassNamespace,
            action: engine.togglePrimary,
            diameter: 92,
            symbolSize: 34,
            symbolWeight: .semibold,
            phase: engine.phase,
            isPausedPrimary: engine.status == .paused
        )
        .anchorPreference(key: PrimaryControlCenterPreferenceKey.self, value: .center) { $0 }
    }

    private var resetButton: some View {
        ResetCycleControl(engine: engine, namespace: controlGlassNamespace)
    }

    private var skipButton: some View {
        TimerControlButton(
            symbol: "forward.fill",
            label: Text("Skip"),
            isEnabled: engine.status != .complete,
            glassID: "skip",
            namespace: controlGlassNamespace,
            action: engine.onSkip
        )
        #if os(iOS)
        .accessibilityShowsLargeContentViewer {
            Label("Skip", systemImage: "forward.fill")
        }
        #endif
    }
}

struct PrimaryControlCenterPreferenceKey: PreferenceKey {
    static let defaultValue: Anchor<CGPoint>? = nil

    static func reduce(value: inout Anchor<CGPoint>?, nextValue: () -> Anchor<CGPoint>?) {
        value = nextValue() ?? value
    }
}
