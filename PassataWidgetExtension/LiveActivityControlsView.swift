import AppIntents
import SwiftUI

struct LiveActivityControlsView: View {
    enum Surface {
        case lockScreen
        case dynamicIsland
    }

    let state: PassataActivityDisplayState
    let surface: Surface

    private var phaseColours: PhaseColours {
        PassataPalette.colours(for: state.phase)
    }

    @ViewBuilder
    var body: some View {
        switch state.render {
        case .running, .paused:
            HStack(spacing: 8) {
                primaryButton
                skipButton
            }
        case .idle, .complete:
            EmptyView()
        }
    }

    @ViewBuilder
    private var primaryButton: some View {
        switch state.render {
        case .running:
            Button(intent: PauseTimerIntent(phase: state.phase, sessionIndex: state.sessionIndex)) {
                LiveActivityControlSymbol(name: "pause.fill", size: 16, color: primaryForeground)
                    .frame(width: 48, height: 48)
                    .background(primaryBackground, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Pause")
            .accessibilityHint("Pauses the current phase.")
        case .paused:
            Button(intent: ResumeTimerIntent(phase: state.phase, sessionIndex: state.sessionIndex)) {
                LiveActivityControlSymbol(name: "play.fill", size: 16, color: primaryForeground)
                    .frame(width: 48, height: 48)
                    .background(primaryBackground, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Resume")
            .accessibilityHint("Resumes the current phase.")
        case .idle, .complete:
            EmptyView()
        }
    }

    private var skipButton: some View {
        Button(intent: SkipPhaseIntent(phase: state.phase, sessionIndex: state.sessionIndex)) {
            LiveActivityControlSymbol(name: "forward.fill", size: 15, color: .white)
                .frame(width: 48, height: 48)
                .background(.white.opacity(0.13), in: Circle())
                .overlay {
                    Circle()
                        .stroke(.white.opacity(0.24), lineWidth: 1)
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Skip to the next phase")
        .accessibilityHint("Moves to the next phase.")
    }

    private var primaryBackground: Color {
        switch surface {
        case .lockScreen: .white
        case .dynamicIsland: phaseColours.onBlack
        }
    }

    private var primaryForeground: Color {
        switch surface {
        case .lockScreen: phaseColours.background
        case .dynamicIsland: .black
        }
    }
}

private struct LiveActivityControlSymbol: View {
    let name: String
    let size: CGFloat
    let color: Color

    var body: some View {
        Image(systemName: name)
            .font(.system(size: size, weight: .bold))
            .foregroundStyle(color)
    }
}
