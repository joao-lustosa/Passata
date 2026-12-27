import SwiftUI

struct DynamicIslandExpandedView: View {
    let state: PassataActivityAttributes.ContentState

    private var accent: Color { PassataPalette.colours(for: state.phase, theme: state.theme ?? .tomato).onBlack }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 0) {
                LiveActivityTimeText(render: state.render)
                    .font(.system(size: 48, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(accent)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                LiveActivityControlsView(state: state, surface: .dynamicIsland)
                    .frame(width: 104, height: 48)
            }
            .frame(height: 48)
            LiveActivityLinearProgressBar(render: state.render, accent: accent, track: .white.opacity(0.2))
                .frame(height: 6)
        }
    }

    var phaseLabel: some View {
        Text(state.phase.displayName)
            .font(.system(size: 15, weight: .bold))
            .foregroundStyle(accent)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }

    var statusLabel: some View {
        LiveActivityContextLabel(state: state)
        .font(.system(size: 15, weight: .bold))
        .foregroundStyle(.white.opacity(0.7))
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }
}

#Preview("Dynamic Island expanded progress states") {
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
            let view = DynamicIslandExpandedView(state: state)
            VStack(spacing: 8) {
                HStack {
                    view.phaseLabel
                    Spacer()
                    view.statusLabel
                }
                view
            }
            .padding(16)
            .frame(width: 358, alignment: .leading)
            .background(.black)
        }
    }
}
