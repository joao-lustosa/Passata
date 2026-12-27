enum Phase: String, Codable, CaseIterable {
    case focus
    case shortBreak
    case longBreak
}

struct CycleRules: Equatable {
    let sessionsPerCycle: Int
    let longBreakEnabled: Bool
    let autoStartBreaks: Bool
    let autoStartFocus: Bool

    init(
        sessionsPerCycle: Int,
        longBreakEnabled: Bool = true,
        autoStartBreaks: Bool = true,
        autoStartFocus: Bool = true
    ) {
        self.sessionsPerCycle = sessionsPerCycle
        self.longBreakEnabled = longBreakEnabled
        self.autoStartBreaks = autoStartBreaks
        self.autoStartFocus = autoStartFocus
    }

    func endsCycle(after phase: Phase, sessionIndex: Int) -> Bool {
        phase == .longBreak || (!longBreakEnabled && phase == .shortBreak && sessionIndex >= sessionsPerCycle)
    }

    func continuesAutomatically(after phase: Phase, sessionIndex: Int) -> Bool {
        guard !endsCycle(after: phase, sessionIndex: sessionIndex) else { return false }
        let next = phase.next(sessionIndex: sessionIndex, rules: self).phase
        return next == .focus ? autoStartFocus : autoStartBreaks
    }
}

extension Phase {
    static func displayedSessionCount(sessionIndex: Int, sessionsPerCycle: Int) -> Int {
        max(sessionsPerCycle, sessionIndex)
    }

    func filledSessionCount(sessionIndex: Int) -> Int {
        self == .focus ? sessionIndex - 1 : sessionIndex
    }

    var displayName: String {
        switch self {
        case .focus: "Focus"
        case .shortBreak: "Short Break"
        case .longBreak: "Long Break"
        }
    }

    func next(sessionIndex: Int, sessionsPerCycle: Int) -> (phase: Phase, sessionIndex: Int) {
        next(sessionIndex: sessionIndex, rules: CycleRules(sessionsPerCycle: sessionsPerCycle))
    }

    func next(sessionIndex: Int, rules: CycleRules) -> (phase: Phase, sessionIndex: Int) {
        switch self {
        case .focus:
            let nextPhase: Phase = sessionIndex >= rules.sessionsPerCycle && rules.longBreakEnabled
                ? .longBreak
                : .shortBreak
            return (nextPhase, sessionIndex)
        case .shortBreak:
            let nextSessionIndex = !rules.longBreakEnabled && sessionIndex >= rules.sessionsPerCycle
                ? 1
                : sessionIndex + 1
            return (.focus, nextSessionIndex)
        case .longBreak:
            return (.focus, 1)
        }
    }
}

extension Phase {
    func sessionCaption(sessionIndex: Int, sessionsPerCycle: Int) -> String {
        let total = Phase.displayedSessionCount(sessionIndex: sessionIndex, sessionsPerCycle: sessionsPerCycle)
        if self == .focus {
            return "Session \(sessionIndex) of \(total)"
        }
        return "\(filledSessionCount(sessionIndex: sessionIndex)) of \(total) done"
    }
}
