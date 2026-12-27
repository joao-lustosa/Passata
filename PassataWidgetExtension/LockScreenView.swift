import SwiftUI

struct LockScreenView: View {
    let state: PassataActivityAttributes.ContentState

    private var accent: Color { PassataPalette.accent(for: state.phase, theme: state.theme ?? .tomato) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(state.phase.displayName)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(accent)
                Spacer(minLength: 6)
                Text(state.phase.sessionCaption(
                    sessionIndex: state.sessionIndex, sessionsPerCycle: state.sessionsPerCycle
                ))
                .font(.system(size: 13))
                .foregroundStyle(PassataPalette.ink2)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)

            HStack(alignment: .firstTextBaseline) {
                LiveActivityTimeText(render: state.render)
                    .font(.system(size: 52, weight: .light))
                    .monospacedDigit()
                    .tracking(-1.5)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Spacer(minLength: 4)
                if case .paused = state.render {
                    Text("Paused")
                        .font(.subheadline.weight(.semibold))
                        .fixedSize()
                }
            }
            .foregroundStyle(PassataPalette.ink)

            LiveActivityLinearProgressBar(render: state.render, accent: accent, track: PassataPalette.activityTrack)
        }
        .padding(18)
    }
}

#Preview("Lock Screen progress states") {
    let now = Date()
    let states = [
        PassataActivityAttributes.ContentState(phase: .focus, sessionIndex: 1, sessionsPerCycle: 4, render: .idle(phaseDurationSeconds: 1500)),
        PassataActivityAttributes.ContentState(phase: .focus, sessionIndex: 1, sessionsPerCycle: 4, render: .running(phaseStart: now.addingTimeInterval(-300), phaseEnd: now.addingTimeInterval(1200))),
        PassataActivityAttributes.ContentState(phase: .focus, sessionIndex: 1, sessionsPerCycle: 4, render: .paused(remainingSeconds: 600, phaseDurationSeconds: 1500)),
        PassataActivityAttributes.ContentState(phase: .focus, sessionIndex: 1, sessionsPerCycle: 4, render: .complete)
    ]

    return VStack(spacing: 12) {
        ForEach(Array(states.enumerated()), id: \.offset) { _, state in
            LockScreenView(state: state)
                .background(PassataPalette.activityBackground)
                .environment(\.colorScheme, .dark)
        }
    }
}
