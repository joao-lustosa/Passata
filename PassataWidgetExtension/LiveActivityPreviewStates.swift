import Foundation

enum LiveActivityPreviewStates {
    static var all: [PassataActivityDisplayState] {
        let now = Date()
        return [
            state(render: .idle(phaseDurationSeconds: 1_500)),
            state(render: .running(phaseStart: now.addingTimeInterval(-300), phaseEnd: now.addingTimeInterval(1_200))),
            state(render: .paused(remainingSeconds: 600, phaseDurationSeconds: 1_500)),
            state(render: .complete)
        ]
    }

    private static func state(render: RenderState) -> PassataActivityDisplayState {
        PassataActivityDisplayState(phase: .focus, sessionIndex: 1, sessionsPerCycle: 4, render: render)
    }
}
