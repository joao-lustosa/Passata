import ActivityKit
import Foundation

nonisolated struct PassataActivityAttributes: ActivityAttributes {
    nonisolated struct ContentState: Codable, Hashable {
        var phase: Phase
        var sessionIndex: Int
        var sessionsPerCycle: Int
        var render: RenderState
        var spikeFollowUp: ScheduledSpikePhase? = nil

        nonisolated func displayed(isStale: Bool) -> Self {
            guard let spikeFollowUp,
                  case .running(_, let firstPhaseEnd) = render,
                  isStale || Date.now >= firstPhaseEnd else {
                return self
            }
            return Self(
                phase: spikeFollowUp.phase,
                sessionIndex: spikeFollowUp.sessionIndex,
                sessionsPerCycle: sessionsPerCycle,
                render: .running(phaseStart: spikeFollowUp.phaseStart, phaseEnd: spikeFollowUp.phaseEnd)
            )
        }
    }
}

nonisolated struct ScheduledSpikePhase: Codable, Hashable, Sendable {
    let phase: Phase
    let sessionIndex: Int
    let phaseStart: Date
    let phaseEnd: Date
}
