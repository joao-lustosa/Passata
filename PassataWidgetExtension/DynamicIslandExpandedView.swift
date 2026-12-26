import SwiftUI

struct DynamicIslandExpandedView: View {
    let state: PassataActivityAttributes.ContentState
    var isStale = false

    private let track = Color.white.opacity(0.22)
    private var displayedState: PassataActivityAttributes.ContentState { state.displayed(isStale: isStale) }
    private var accent: Color { PassataPalette.accent(for: displayedState.phase) }

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 12) {
                SpikeLiveActivityControlsView(render: displayedState.render)
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 5) {
                    Text(displayedState.phase.displayName)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(accent)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    LiveActivitySessionDotsView(
                        phase: displayedState.phase,
                        sessionIndex: displayedState.sessionIndex,
                        sessionsPerCycle: displayedState.sessionsPerCycle,
                        accent: accent
                    )
                }
                LiveActivityTimeText(render: displayedState.render)
                    .font(.system(size: 40, weight: .light))
                    .monospacedDigit()
                    .foregroundStyle(accent)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 132, alignment: .trailing)
            }
            .frame(height: 48)

            LiveActivityLinearProgressBar(render: displayedState.render, accent: accent, track: track)
                .frame(height: 4)
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 4)
    }


}

#Preview("Dynamic Island expanded progress states") {
    let now = Date()
    let states = [
        PassataActivityAttributes.ContentState(phase: .focus, sessionIndex: 1, sessionsPerCycle: 4, render: .idle(phaseDurationSeconds: 1500)),
        PassataActivityAttributes.ContentState(phase: .focus, sessionIndex: 1, sessionsPerCycle: 4, render: .running(phaseStart: now.addingTimeInterval(-300), phaseEnd: now.addingTimeInterval(1200))),
        PassataActivityAttributes.ContentState(phase: .focus, sessionIndex: 1, sessionsPerCycle: 4, render: .paused(remainingSeconds: 600, phaseDurationSeconds: 1500)),
        PassataActivityAttributes.ContentState(phase: .focus, sessionIndex: 1, sessionsPerCycle: 4, render: .complete)
    ]

    return VStack(spacing: 12) {
        ForEach(Array(states.enumerated()), id: \.offset) { _, state in
            DynamicIslandExpandedView(state: state)
                .background(.black)
        }
    }
}
