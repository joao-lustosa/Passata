import SwiftUI

struct LockScreenView: View {
    let state: PassataActivityAttributes.ContentState

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(state.phase.displayName)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white)
                Spacer(minLength: 6)
                LiveActivityContextLabel(state: state)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(.white.opacity(0.8))
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)

            HStack(alignment: .center) {
                LiveActivityTimeText(render: state.render)
                    .font(.system(size: 46, weight: .bold))
                    .monospacedDigit()
                    .tracking(-1.5)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Spacer(minLength: 0)
                LiveActivityControlsView(state: state, surface: .lockScreen)
                    .frame(width: 104, height: 48)
            }
            .frame(height: 48)
            .foregroundStyle(.white)

            LiveActivityLinearProgressBar(render: state.render, accent: .white, track: .white.opacity(0.24))
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
    }

}

#Preview("Lock Screen progress states") {
    let now = Date()
    let renders: [RenderState] = [
        .idle(phaseDurationSeconds: 1500),
        .running(phaseStart: now.addingTimeInterval(-300), phaseEnd: now.addingTimeInterval(1200)),
        .paused(remainingSeconds: 600, phaseDurationSeconds: 1500),
        .complete
    ]
    let states = ColourTheme.allCases.flatMap { theme in
        renders.map { render in
            PassataActivityAttributes.ContentState(
                phase: .focus,
                sessionIndex: 1,
                sessionsPerCycle: 4,
                render: render,
                theme: theme
            )
        }
    }

    return VStack(spacing: 12) {
        ForEach(Array(states.enumerated()), id: \.offset) { _, state in
            LockScreenView(state: state)
                .background(PassataPalette.colours(for: state.phase, theme: state.theme ?? .tomato).background)
                .environment(\.colorScheme, .dark)
        }
    }
}
