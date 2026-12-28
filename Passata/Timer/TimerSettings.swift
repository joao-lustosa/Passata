nonisolated enum PhaseNotificationKind: String, Codable, CaseIterable, Sendable {
    case focus
    case breakCompletion
    case cycle

    static func forCompletedBoundary(_ boundary: PhaseBoundary, cycleRules: CycleRules) -> Self {
        if cycleRules.endsCycle(after: boundary.phase, sessionIndex: boundary.sessionIndex) {
            return .cycle
        }
        return boundary.phase == .focus ? .focus : .breakCompletion
    }
}

nonisolated struct PhaseNotificationChoices: Codable, Equatable, Sendable {
    var focus = true
    var breakCompletion = true
    var cycle = true

    func isEnabled(for kind: PhaseNotificationKind) -> Bool {
        switch kind {
        case .focus: focus
        case .breakCompletion: breakCompletion
        case .cycle: cycle
        }
    }

    mutating func setEnabled(_ isEnabled: Bool, for kind: PhaseNotificationKind) {
        switch kind {
        case .focus: focus = isEnabled
        case .breakCompletion: breakCompletion = isEnabled
        case .cycle: cycle = isEnabled
        }
    }
}

nonisolated extension PhaseNotificationChoices {
    private enum CodingKeys: String, CodingKey {
        case focus, breakCompletion, cycle
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = PhaseNotificationChoices()
        focus = try container.decodeIfPresent(Bool.self, forKey: .focus) ?? defaults.focus
        breakCompletion = try container.decodeIfPresent(Bool.self, forKey: .breakCompletion)
            ?? defaults.breakCompletion
        cycle = try container.decodeIfPresent(Bool.self, forKey: .cycle) ?? defaults.cycle
    }
}

struct TimerSettings: Codable, Equatable {
    var durations = PhaseDurations.classic
    var sessionsPerCycle = Self.classicSessionsPerCycle
    var autoStartBreaks = true
    var autoStartFocus = true
    var longBreakEnabled = true
    var backgroundMotion = BackgroundMotion.full
    var keepScreenAwake = false
    var soundOn = true
    var hapticsOn = true
    var respectSilentMode = true
    var notificationChoices = PhaseNotificationChoices()
}

extension TimerSettings {
    nonisolated static let classicSessionsPerCycle = 4

    private enum CodingKeys: String, CodingKey {
        case durations, sessionsPerCycle, autoStartBreaks, autoStartFocus, longBreakEnabled, backgroundMotion
        case keepScreenAwake
        case soundOn, hapticsOn, respectSilentMode, notificationChoices
    }

    private enum LegacyKeys: String, CodingKey {
        case autoStartNext
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let legacyContainer = try decoder.container(keyedBy: LegacyKeys.self)
        let defaults = TimerSettings()
        durations = try container.decodeIfPresent(PhaseDurations.self, forKey: .durations) ?? defaults.durations
        sessionsPerCycle = (
            try container.decodeIfPresent(Int.self, forKey: .sessionsPerCycle) ?? defaults.sessionsPerCycle
        ).clamped(
            to: DurationBounds.sessionsPerCycle
        )
        let legacyAutoStart = try legacyContainer.decodeIfPresent(Bool.self, forKey: .autoStartNext)
            ?? defaults.autoStartBreaks
        autoStartBreaks = try container.decodeIfPresent(Bool.self, forKey: .autoStartBreaks) ?? legacyAutoStart
        autoStartFocus = try container.decodeIfPresent(Bool.self, forKey: .autoStartFocus) ?? legacyAutoStart
        longBreakEnabled = try container.decodeIfPresent(Bool.self, forKey: .longBreakEnabled)
            ?? defaults.longBreakEnabled
        let storedMotion = try container.decodeIfPresent(String.self, forKey: .backgroundMotion)
        backgroundMotion = storedMotion.flatMap(BackgroundMotion.init(rawValue:)) ?? defaults.backgroundMotion
        keepScreenAwake = try container.decodeIfPresent(Bool.self, forKey: .keepScreenAwake)
            ?? defaults.keepScreenAwake
        soundOn = try container.decodeIfPresent(Bool.self, forKey: .soundOn) ?? defaults.soundOn
        hapticsOn = try container.decodeIfPresent(Bool.self, forKey: .hapticsOn) ?? defaults.hapticsOn
        respectSilentMode = try container.decodeIfPresent(Bool.self, forKey: .respectSilentMode)
            ?? defaults.respectSilentMode
        notificationChoices = try container.decodeIfPresent(PhaseNotificationChoices.self, forKey: .notificationChoices)
            ?? defaults.notificationChoices
    }
}
