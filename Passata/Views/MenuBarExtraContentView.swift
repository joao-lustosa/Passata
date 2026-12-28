import AppKit
import SwiftUI

struct MenuBarExtraContentView: View {
    let engine: TimerEngine
    var motion: BackgroundMotion = .off

    @Namespace private var controlGlassNamespace

    @Environment(\.openWindow) private var openWindow

    private var primaryLabel: String {
        engine.status == .complete ? String(localized: "Complete") : ResetControlRule.primaryLabel(for: engine.status)
    }

    private var primaryIcon: String {
        engine.status == .running ? "pause.fill" : "play.fill"
    }

    private var sessionDescription: String {
        switch engine.status {
        case .paused: String(localized: "Paused")
        case .complete: String(localized: "Complete")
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
                    showsHintInsideRing: false,
                    sessionCaption: sessionDescription
                )
                    .frame(maxWidth: 220, maxHeight: 220)

                GlassEffectContainer(spacing: 12) {
                    HStack(spacing: 24) {
                        ResetCycleControl(engine: engine, namespace: controlGlassNamespace)

                        TimerControlButton(
                            symbol: primaryIcon,
                            label: Text(verbatim: primaryLabel),
                            isEnabled: engine.status != .complete,
                            glassID: "primary",
                            namespace: controlGlassNamespace,
                            action: engine.togglePrimary
                        )

                        TimerControlButton(
                            symbol: "forward.fill",
                            label: Text("Skip"),
                            isEnabled: engine.status != .complete,
                            glassID: "skip",
                            namespace: controlGlassNamespace,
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
    }

    var label: some View {
        menuBarLabel
    }

}
