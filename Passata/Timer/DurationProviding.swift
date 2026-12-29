protocol DurationProviding {
    func duration(for phase: Phase) -> Int
    var cycleRules: CycleRules { get }
}

extension DurationProviding {
    var cycleRules: CycleRules {
        CycleRules(sessionsPerCycle: TimerSettings.classicSessionsPerCycle)
    }
}
