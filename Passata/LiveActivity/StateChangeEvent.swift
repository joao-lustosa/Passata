nonisolated struct StateChangeEvent: Sendable {
    let phase: Phase
    let sessionIndex: Int
    let sessionsPerCycle: Int
    let render: RenderState
    let kind: TimerEngine.TransitionKind
    let continuesAutomatically: Bool
    let theme: ColourTheme?

    init(
        phase: Phase,
        sessionIndex: Int,
        sessionsPerCycle: Int,
        render: RenderState,
        kind: TimerEngine.TransitionKind,
        continuesAutomatically: Bool,
        theme: ColourTheme? = nil
    ) {
        self.phase = phase
        self.sessionIndex = sessionIndex
        self.sessionsPerCycle = sessionsPerCycle
        self.render = render
        self.kind = kind
        self.continuesAutomatically = continuesAutomatically
        self.theme = theme
    }
}
