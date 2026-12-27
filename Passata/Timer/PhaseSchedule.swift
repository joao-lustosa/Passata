import Foundation

struct PhaseSchedule: Equatable {
    let boundaries: [PhaseBoundary]

    init(
        startingPhase: Phase,
        sessionIndex: Int,
        firstPhaseEnd: Date,
        rules: CycleRules,
        durations: PhaseDurations,
        maximumPhases: Int = 16
    ) {
        var boundaries: [PhaseBoundary] = []
        var phase = startingPhase
        var session = sessionIndex
        var phaseEnd = firstPhaseEnd

        while boundaries.count < maximumPhases {
            boundaries.append(PhaseBoundary(phase: phase, sessionIndex: session, phaseEnd: phaseEnd))
            guard rules.continuesAutomatically(after: phase, sessionIndex: session) else { break }
            let next = phase.next(sessionIndex: session, rules: rules)
            phaseEnd = phaseEnd.addingTimeInterval(TimeInterval(durations.seconds(for: next.phase)))
            phase = next.phase
            session = next.sessionIndex
        }

        self.boundaries = boundaries
    }
}
