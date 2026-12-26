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
        HStack(spacing: 6) {
            ForEach(1...displayedSessionsPerCycle, id: \.self) { session in
                let current = phase == .focus && session == sessionIndex
                Capsule()
                    .fill(session <= filledCount || current ? .white : .white.opacity(0.35))
                    .frame(width: current ? 24 : 8, height: 8)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Session progress"))
        .accessibilityValue(Text("Session \(sessionIndex) of \(displayedSessionsPerCycle)"))
    }
}
