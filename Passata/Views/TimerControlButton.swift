import SwiftUI

struct TimerControlButton: View {
    let symbol: String
    let label: Text
    let isEnabled: Bool
    let glassID: String
    let namespace: Namespace.ID
    let action: () -> Void
    var diameter: CGFloat = 56
    var symbolSize: CGFloat = 20
    var symbolWeight: Font.Weight = .medium
    var phase: Phase = .focus
    var isPausedPrimary = false

    private var iconColor: Color {
        isPausedPrimary ? PassataPalette.colours(for: phase).background : .white
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: symbolSize, weight: symbolWeight))
                .foregroundStyle(iconColor)
                .frame(width: diameter, height: diameter)
                .contentShape(Circle())
                .glassEffect(
                    isPausedPrimary
                        ? .regular.tint(.white).interactive()
                        : .regular.interactive(),
                    in: Circle()
                )
                .glassEffectID(glassID, in: namespace)
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.35)
        .accessibilityLabel(label)
        .passataMacHoverFeedback()
    }
}

struct ResetCycleControl: View {
    let engine: TimerEngine
    let namespace: Namespace.ID

    @State private var isShowingRestartCycleConfirmation = false

    private var resetAction: ResetControlAction {
        ResetControlRule.action(for: engine.phase, sessionIndex: engine.sessionIndex, status: engine.status)
    }

    var body: some View {
        TimerControlButton(
            symbol: "arrow.counterclockwise",
            label: Text("Reset"),
            isEnabled: resetAction != .disabled,
            glassID: "reset",
            namespace: namespace,
            action: reset
        )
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
        .alert("Restart cycle?", isPresented: $isShowingRestartCycleConfirmation) {
            Button("Restart Cycle", role: .destructive) { engine.restartCycle() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your progress in this cycle will be lost.")
        }
    }

    private func reset() {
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
