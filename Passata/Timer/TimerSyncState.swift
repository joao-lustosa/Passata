import Foundation

nonisolated struct TimerSyncState: Equatable, Sendable {
    let phase: Phase
    let sessionIndex: Int
    let render: RenderState
    let cycleRules: CycleRules
    let upcomingBoundaries: [PhaseBoundary]

    var sessionsPerCycle: Int { cycleRules.sessionsPerCycle }

    var continuesAutomatically: Bool {
        cycleRules.continuesAutomatically(after: phase, sessionIndex: sessionIndex)
    }
}
