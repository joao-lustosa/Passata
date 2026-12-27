import ActivityKit
import Foundation

nonisolated struct PassataActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var phase: Phase
        var sessionIndex: Int
        var sessionsPerCycle: Int
        var render: RenderState
        var followUp: PassataActivityFollowUp? = nil

        func displayed(at date: Date, isStale: Bool) -> PassataActivityDisplayState {
            guard let followUp,
                  case .running(_, let phaseEnd) = render,
                  isStale || date >= phaseEnd else {
                return PassataActivityDisplayState(
                    phase: phase,
                    sessionIndex: sessionIndex,
                    sessionsPerCycle: sessionsPerCycle,
                    render: render
                )
            }

            switch followUp {
            case .phase(let nextPhase, let nextSessionIndex, let phaseStart, let phaseEnd):
                return PassataActivityDisplayState(
                    phase: nextPhase,
                    sessionIndex: nextSessionIndex,
                    sessionsPerCycle: sessionsPerCycle,
                    render: .running(phaseStart: phaseStart, phaseEnd: phaseEnd)
                )
            case .waiting, .complete:
                return PassataActivityDisplayState(
                    phase: phase,
                    sessionIndex: sessionIndex,
                    sessionsPerCycle: sessionsPerCycle,
                    render: .complete
                )
            }
        }
    }
}

nonisolated enum PassataActivityFollowUp: Codable, Hashable, Sendable {
    case phase(phase: Phase, sessionIndex: Int, phaseStart: Date, phaseEnd: Date)
    case waiting
    case complete
}

nonisolated struct PassataActivityDisplayState: Equatable, Sendable {
    let phase: Phase
    let sessionIndex: Int
    let sessionsPerCycle: Int
    let render: RenderState
}
