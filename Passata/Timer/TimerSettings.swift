struct TimerSettings: Codable, Equatable {
    var durations = PhaseDurations.classic
    var sessionsPerCycle = Self.classicSessionsPerCycle
    var autoStartBreaks = true
    var autoStartFocus = true
    var longBreakEnabled = true
    var colourTheme = ColourTheme.tomato
    var backgroundMotion = BackgroundMotion.full
    var keepScreenAwake = false
    var soundOn = true
    var hapticsOn = true
    var respectSilentMode = true
}

extension TimerSettings {
    nonisolated static let classicSessionsPerCycle = 4

    private enum CodingKeys: String, CodingKey {
        case durations, sessionsPerCycle, autoStartBreaks, autoStartFocus, longBreakEnabled, colourTheme, backgroundMotion
        case keepScreenAwake
        case soundOn, hapticsOn, respectSilentMode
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
        let storedTheme = try container.decodeIfPresent(String.self, forKey: .colourTheme)
        colourTheme = storedTheme.flatMap(ColourTheme.init(rawValue:)) ?? defaults.colourTheme
        let storedMotion = try container.decodeIfPresent(String.self, forKey: .backgroundMotion)
        backgroundMotion = storedMotion.flatMap(BackgroundMotion.init(rawValue:)) ?? defaults.backgroundMotion
        keepScreenAwake = try container.decodeIfPresent(Bool.self, forKey: .keepScreenAwake)
            ?? defaults.keepScreenAwake
        soundOn = try container.decodeIfPresent(Bool.self, forKey: .soundOn) ?? defaults.soundOn
        hapticsOn = try container.decodeIfPresent(Bool.self, forKey: .hapticsOn) ?? defaults.hapticsOn
        respectSilentMode = try container.decodeIfPresent(Bool.self, forKey: .respectSilentMode)
            ?? defaults.respectSilentMode
    }
}
