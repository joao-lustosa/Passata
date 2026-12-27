struct CyclePreview: Equatable {
    let segments: [Phase]
    let totalSeconds: Int
    private let phaseDurations: PhaseDurations

    init(settings: TimerSettings) {
        let rules = CycleRules(
            sessionsPerCycle: settings.sessionsPerCycle,
            longBreakEnabled: settings.longBreakEnabled
        )
        var phase = Phase.focus
        var sessionIndex = 1
        var segments: [Phase] = []

        while true {
            segments.append(phase)
            if rules.endsCycle(after: phase, sessionIndex: sessionIndex) { break }
            let next = phase.next(sessionIndex: sessionIndex, rules: rules)
            phase = next.phase
            sessionIndex = next.sessionIndex
        }

        self.segments = segments
        phaseDurations = settings.durations
        totalSeconds = segments.reduce(0) { $0 + settings.durations.seconds(for: $1) }
    }

    func segmentWidths(availableWidth: Double, spacing: Double, minimumWidth: Double) -> [Double] {
        guard !segments.isEmpty else { return [] }
        let widthAfterSpacing = max(0, availableWidth - spacing * Double(segments.count - 1))
        let minimum = min(minimumWidth, widthAfterSpacing / Double(segments.count))
        let flexibleWidth = max(0, widthAfterSpacing - minimum * Double(segments.count))
        let weights = segments.map { Double(phaseDurations.seconds(for: $0)) }
        let totalWeight = weights.reduce(0, +)
        return weights.map { minimum + flexibleWidth * $0 / totalWeight }
    }
}
