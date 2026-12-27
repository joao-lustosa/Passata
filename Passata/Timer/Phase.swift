import Foundation

nonisolated enum Phase: String, Codable, CaseIterable, Sendable {
    case focus
    case shortBreak
    case longBreak
}

nonisolated struct CycleRules: Equatable, Sendable {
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
        case .focus: String(localized: "Focus")
        case .shortBreak: String(localized: "Short Break")
        case .longBreak: String(localized: "Long Break")
        }
    }

    nonisolated func next(sessionIndex: Int, rules: CycleRules) -> (phase: Phase, sessionIndex: Int) {
        switch self {
        case .focus:
            let nextPhase: Phase = sessionIndex >= rules.sessionsPerCycle && rules.longBreakEnabled
                ? .longBreak
                : .shortBreak
            return (nextPhase, sessionIndex)
        case .shortBreak:
            let nextSessionIndex = sessionIndex >= rules.sessionsPerCycle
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
            return String(localized: "Session {current} of {total}")
                .replacingOccurrences(of: "{current}", with: String(sessionIndex))
                .replacingOccurrences(of: "{total}", with: String(total))
        }
        return String(localized: "Session {current} of {total}")
            .replacingOccurrences(of: "{current}", with: String(filledSessionCount(sessionIndex: sessionIndex)))
            .replacingOccurrences(of: "{total}", with: String(total))
    }
}
