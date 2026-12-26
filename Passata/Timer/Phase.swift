enum Phase: String, Codable, CaseIterable {
    case focus
    case shortBreak
    case longBreak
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
        switch self {
        case .focus:
            return sessionIndex >= sessionsPerCycle ? (.longBreak, sessionIndex) : (.shortBreak, sessionIndex)
        case .shortBreak:
            return (.focus, sessionIndex + 1)
        case .longBreak:
            return (.focus, 1)
        }
    }
}

extension Phase {
    func nextPhaseCaption(sessionIndex: Int, sessionsPerCycle: Int) -> String {
        let upcoming = next(sessionIndex: sessionIndex, sessionsPerCycle: sessionsPerCycle)
        switch upcoming.phase {
        case .focus: return "Focus next"
        case .shortBreak: return "Short break next"
        case .longBreak: return "Long break next"
        }
    }

    func sessionCaption(sessionIndex: Int, sessionsPerCycle: Int) -> String {
        let total = Phase.displayedSessionCount(sessionIndex: sessionIndex, sessionsPerCycle: sessionsPerCycle)
        if self == .focus {
            return "Session \(sessionIndex) of \(total)"
        }
        return "\(filledSessionCount(sessionIndex: sessionIndex)) of \(total) done"
    }
}
