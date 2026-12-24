import SwiftUI

struct SessionDotsView: View {
    let phase: Phase
    let sessionIndex: Int
    let sessionsPerCycle: Int

    private var filledCount: Int {
        phase.filledSessionCount(sessionIndex: sessionIndex)
    }

    private var displayedSessionsPerCycle: Int {
        Phase.displayedSessionCount(sessionIndex: sessionIndex, sessionsPerCycle: sessionsPerCycle)
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 6) {
                ForEach(1...displayedSessionsPerCycle, id: \.self) { session in
                    let current = phase == .focus && session == sessionIndex
                    Capsule()
                        .fill(session <= filledCount || current ? PassataPalette.accent(for: phase) : PassataPalette.track)
                        .frame(width: current ? 24 : 8, height: 8)
                }
            }
            Text(phase.sessionCaption(sessionIndex: sessionIndex, sessionsPerCycle: sessionsPerCycle))
                .font(.footnote)
                .foregroundStyle(PassataPalette.ink2)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Session \(sessionIndex) of \(displayedSessionsPerCycle)")
    }
}
