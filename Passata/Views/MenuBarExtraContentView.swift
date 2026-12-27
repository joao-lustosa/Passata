import AppKit
import SwiftUI

struct MenuBarExtraContentView: View {
    let engine: TimerEngine
    var theme: ColourTheme = .tomato
    var motion: BackgroundMotion = .off

    @State private var isShowingRestartCycleConfirmation = false
    @Namespace private var controlGlassNamespace

    @Environment(\.openWindow) private var openWindow

    private var primaryLabel: String {
        engine.status == .complete ? "Complete" : ResetControlRule.primaryLabel(for: engine.status)
    }

    private var primaryIcon: String {
        engine.status == .running ? "pause.fill" : "play.fill"
    }

    private var resetAction: ResetControlAction {
        ResetControlRule.action(for: engine.phase, sessionIndex: engine.sessionIndex, status: engine.status)
    }

    private var sessionDescription: String {
        switch engine.status {
        case .paused: "Paused"
        case .complete: "Complete"
        case .idle, .running:
            engine.phase.sessionCaption(
                sessionIndex: engine.sessionIndex,
                sessionsPerCycle: engine.sessionsPerCycle
            )
        }
    }

    private var menuBarLabel: some View {
        HStack(spacing: 4) {
            Image(systemName: "timer")
            Text(engine.remainingSeconds.asClockString)
                .monospacedDigit()
        }
    }

    var body: some View {
        ZStack {
            LivingBackgroundView(
                phase: engine.phase,
                theme: theme,
                motion: motion,
                timerIsRunning: engine.status == .running
            )

            VStack(spacing: 12) {
                HStack {
                    Text(engine.phase.displayName)
                        .font(.headline.weight(.semibold))
                }
                .foregroundStyle(.white)
                .accessibilityElement(children: .combine)

                ProgressRingView(
                    engine: engine,
                    theme: theme,
                    showsHintInsideRing: false,
                    sessionCaption: sessionDescription
                )
                    .frame(maxWidth: 220, maxHeight: 220)

                GlassEffectContainer(spacing: 12) {
                    HStack(spacing: 24) {
                        controlButton(
                            symbol: "arrow.counterclockwise",
                            label: "Reset",
                            isEnabled: resetAction != .disabled,
                            glassID: "reset"
                        ) {
                            performReset()
                        }
                        .accessibilityHint(ResetControlRule.accessibilityHint(for: resetAction))
                        .accessibilityAction(named: Text("Restart Cycle"), requestRestartCycle)
                        .contextMenu {
                            Button("Restart Cycle", systemImage: "arrow.counterclockwise", action: requestRestartCycle)
                        }

                        controlButton(
                            symbol: primaryIcon,
                            label: primaryLabel,
                            isEnabled: engine.status != .complete,
                            glassID: "primary",
                            action: engine.togglePrimary
                        )

                        controlButton(
                            symbol: "forward.fill",
                            label: "Skip",
                            isEnabled: engine.status != .complete,
                            glassID: "skip",
                            action: engine.onSkip
                        )
                    }
                }

                Spacer(minLength: 0)
                Rectangle().fill(.white.opacity(0.28)).frame(height: 1)
                HStack {
                    Button("Open Passata") { openWindow(id: "main") }
                    Spacer()
                    Button("Quit Passata") { NSApplication.shared.terminate(nil) }
                }
                .font(.system(size: 13, weight: .medium))
                .buttonStyle(.plain)
                .foregroundStyle(.white)
            }
            .padding(18)
            .frame(width: 320, height: 440)
            .foregroundStyle(.white)
            .environment(\.colorScheme, .dark)
        }
        .background(PassataPalette.background)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .alert("Restart cycle?", isPresented: $isShowingRestartCycleConfirmation) {
            Button("Restart Cycle", role: .destructive) { engine.restartCycle() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your progress in this cycle will be lost.")
        }
    }

    var label: some View {
        menuBarLabel
    }

    private func controlButton(
        symbol: String,
        label: String,
        isEnabled: Bool,
        glassID: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(.white)
                .frame(width: 56, height: 56)
                .contentShape(Circle())
                .glassEffect(.regular.interactive(), in: Circle())
                .glassEffectID(glassID, in: controlGlassNamespace)
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.35)
        .accessibilityLabel(label)
        .passataMacHoverFeedback()
    }

    private func performReset() {
        resetAction.perform(on: engine)
    }

    private func requestRestartCycle() {
        if ResetControlRule.requiresRestartCycleConfirmation(for: engine.status) {
            isShowingRestartCycleConfirmation = true
        } else {
            engine.restartCycle()
        }
    }
}
