import SwiftUI

struct ControlsBarView: View {
    let engine: TimerEngine

    @State private var isShowingRestartCycleConfirmation = false

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var primaryLabel: String {
        ResetControlRule.primaryLabel(for: engine.status)
    }

    private var resetAction: ResetControlAction {
        ResetControlRule.action(for: engine.phase, sessionIndex: engine.sessionIndex, status: engine.status)
    }

    private var primaryIcon: String {
        engine.status == .running ? "pause.fill" : "play.fill"
    }

    var body: some View {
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
                    primaryButton.frame(width: 168)
                    Spacer(minLength: 0)
                    skipButton
                }
                .frame(maxWidth: 328)
            }
        }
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
            Label(primaryLabel, systemImage: primaryIcon)
                .font(.headline)
                .foregroundStyle(PassataPalette.onAccent)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, minHeight: 64)
                .background(PassataPalette.accent(for: engine.phase), in: Capsule())
                .contentShape(Capsule())
        }
        .disabled(engine.status == .complete)
        .opacity(engine.status == .complete ? 0.35 : 1)
        .passataMacHoverFeedback()
    }

    private var resetButton: some View {
        Button("Reset", systemImage: "arrow.counterclockwise") {
            resetAction.perform(on: engine)
        }
        .modifier(RoundControlStyle())
        .disabled(resetAction == .disabled)
        .opacity(resetAction == .disabled ? 0.35 : 1)
        .accessibilityHint(ResetControlRule.accessibilityHint(for: resetAction))
        .accessibilityAction(named: Text("Restart Cycle"), requestRestartCycle)
        .contextMenu {
            Button("Restart Cycle", systemImage: "arrow.counterclockwise", action: requestRestartCycle)
        }
    }

    private var skipButton: some View {
        Button("Skip", systemImage: "forward.fill", action: engine.onSkip)
            .modifier(RoundControlStyle())
            .disabled(engine.status == .complete)
            .opacity(engine.status == .complete ? 0.35 : 1)
    }

    private func requestRestartCycle() {
        if ResetControlRule.requiresRestartCycleConfirmation(for: engine.status) {
            isShowingRestartCycleConfirmation = true
        } else {
            engine.restartCycle()
        }
    }
}

private struct RoundControlStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .labelStyle(.iconOnly)
            .font(.system(size: 20, weight: .medium))
            .foregroundStyle(PassataPalette.ink)
            .frame(width: 56, height: 56)
            .background(PassataPalette.surface, in: Circle())
            .contentShape(Circle())
            #if os(iOS)
            .accessibilityShowsLargeContentViewer()
            #endif
            .passataMacHoverFeedback()
    }
}
