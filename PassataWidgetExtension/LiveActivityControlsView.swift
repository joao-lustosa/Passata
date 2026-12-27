import AppIntents
import SwiftUI

struct LiveActivityControlsView: View {
    enum Surface {
        case lockScreen
        case dynamicIsland
    }

    let state: PassataActivityAttributes.ContentState
    let surface: Surface

    private var phaseColours: PhaseColours {
        PassataPalette.colours(for: state.phase, theme: state.theme ?? .tomato)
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
                Image(systemName: "pause.fill")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(primaryForeground)
                    .frame(width: 48, height: 48)
                    .background(primaryBackground, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Pause")
            .accessibilityHint("Pauses the current phase.")
        case .paused:
            Button(intent: ResumeTimerIntent(phase: state.phase, sessionIndex: state.sessionIndex)) {
                Image(systemName: "play.fill")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(primaryForeground)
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
            Image(systemName: "forward.fill")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(.white)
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
