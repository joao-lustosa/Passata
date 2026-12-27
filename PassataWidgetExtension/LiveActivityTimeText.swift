import SwiftUI

struct LiveActivityTimeText: View {
    let render: RenderState

    @ViewBuilder
    var body: some View {
        switch render {
        case let .running(phaseStart, phaseEnd):
            Text(timerInterval: phaseStart...phaseEnd, countsDown: true)
        case let .idle(seconds), let .paused(seconds, _):
            Text(seconds.asClockString)
        case .complete:
            Text(verbatim: "0:00")
        }
    }
}

struct LiveActivityContextLabel: View {
    let state: PassataActivityAttributes.ContentState

    @ViewBuilder
    var body: some View {
        switch state.render {
        case .running:
            Text(state.phase.sessionCaption(sessionIndex: state.sessionIndex, sessionsPerCycle: state.sessionsPerCycle))
        case .idle:
            Text("Waiting")
        case .paused:
            Text("Paused")
        case .complete:
            Text("Complete")
        }
    }
}
