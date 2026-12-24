import SwiftUI

struct DynamicIslandExpandedView: View {
    let state: PassataActivityAttributes.ContentState

    private var accent: Color { PassataPalette.accent(for: state.phase) }

    var body: some View {
        VStack(spacing: 8) {
            LiveActivityTimeText(render: state.render)
                .font(.system(size: 44, weight: .light))
                .monospacedDigit()
                .foregroundStyle(accent)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(height: 48)
                .frame(maxWidth: .infinity)
                .overlay(alignment: .trailing) {
                    if case .paused = state.render {
                        Text("Paused").font(.caption.weight(.semibold)).foregroundStyle(.white)
                    }
                }
            LiveActivityLinearProgressBar(render: state.render, accent: accent, track: PassataPalette.activityTrack)
                .frame(height: 6)
        }
        .dynamicIsland(verticalPlacement: .belowIfTooWide)
    }

    var phaseLabel: some View {
        Text(state.phase.displayName)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(accent)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }

    var sessionCaption: some View {
        Text(state.phase.sessionCaption(
            sessionIndex: state.sessionIndex, sessionsPerCycle: state.sessionsPerCycle
        ))
        .font(.caption2)
        .foregroundStyle(.white.opacity(0.7))
        .lineLimit(1)
        .minimumScaleFactor(0.7)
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
