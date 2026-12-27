import Foundation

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
