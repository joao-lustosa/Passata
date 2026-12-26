import AppKit
import SwiftUI

struct MenuBarExtraContentView: View {
    let engine: TimerEngine

    @State private var isShowingRestartCycleConfirmation = false

    @Environment(\.openWindow) private var openWindow

    private var phaseLabel: String {
        engine.phase.displayName
    }

    private var primaryLabel: String {
        engine.status == .complete ? "Complete" : ResetControlRule.primaryLabel(for: engine.status)
    }

    private var resetAction: ResetControlAction {
        ResetControlRule.action(for: engine.phase, sessionIndex: engine.sessionIndex, status: engine.status)
    }

    private var timeLabel: String {
        engine.remainingSeconds.asClockString
    }

    private var accent: Color { PassataPalette.accent(for: engine.phase) }

    private var progress: Double {
        let duration = engine.currentPhaseDuration
        guard duration > 0 else { return 0 }
        return min(1, max(0, 1 - Double(engine.remainingSeconds) / Double(duration)))
    }

    private var menuBarLabel: some View {
        HStack(spacing: 4) {
            Image(systemName: "timer")
            Text(timeLabel)
                .monospacedDigit()
        }
    }

    var body: some View {
        ZStack {
            LivingBackgroundView(
                phase: engine.phase,
                theme: .tomato,
                motion: .off,
                timerIsRunning: engine.status == .running
            )

            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline) {
                    Text(phaseLabel)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(accent)
                    Spacer()
                    if engine.status == .paused {
                        Text("Paused")
                    } else if engine.status == .complete {
                        Text("Complete")
                    } else {
                        Text(engine.phase.sessionCaption(
                            sessionIndex: engine.sessionIndex,
                            sessionsPerCycle: engine.sessionsPerCycle
                        ))
                        .foregroundStyle(PassataPalette.ink2)
                    }
                }
                .accessibilityElement(children: .combine)

                Text(timeLabel)
                    .font(.system(size: 48, weight: .light).monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)

                Capsule()
                    .fill(PassataPalette.track)
                    .frame(height: 6)
                    .overlay(alignment: .leading) {
                        GeometryReader { geometry in
                            Capsule().fill(accent).frame(width: geometry.size.width * progress)
                        }
                    }
                    .accessibilityHidden(true)

                HStack(spacing: 8) {
                    Button(primaryLabel, action: engine.togglePrimary)
                        .disabled(engine.status == .complete)
                        .buttonStyle(MenuTimerButtonStyle(fill: accent, ink: PassataPalette.onAccent))
                    Button("Skip", action: engine.onSkip)
                        .disabled(engine.status == .complete)
                    Button("Reset", action: performReset)
                        .disabled(resetAction == .disabled)
                        .accessibilityLabel("Reset")
                        .accessibilityHint(ResetControlRule.accessibilityHint(for: resetAction))
                        .accessibilityAction(named: Text("Restart Cycle"), requestRestartCycle)
                        .contextMenu {
                            Button("Restart Cycle", systemImage: "arrow.counterclockwise", action: requestRestartCycle)
                        }
                }
                .buttonStyle(MenuTimerButtonStyle(fill: PassataPalette.surface, ink: PassataPalette.ink))

                Spacer(minLength: 0)
                Rectangle().fill(PassataPalette.track).frame(height: 1)
                HStack {
                    Button("Open Passata") { openWindow(id: "main") }
                    Spacer()
                    Button("Quit Passata") { NSApplication.shared.terminate(nil) }
                }
                .buttonStyle(.plain)
            }
            .font(.system(size: 13))
            .foregroundStyle(PassataPalette.ink)
            .padding(18)
            .frame(width: 320, height: 440)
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

private struct MenuTimerButtonStyle: ButtonStyle {
    let fill: Color
    let ink: Color

    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .fontWeight(.semibold)
            .foregroundStyle(ink)
            .frame(maxWidth: .infinity, minHeight: 32)
            .background(fill, in: Capsule())
            .contentShape(Capsule())
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.35)
            .passataMacHoverFeedback()
    }
}
