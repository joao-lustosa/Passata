import Foundation
import Testing
@testable import Passata

@Test
@MainActor
func preEditableDurationsBlobMigratesMinutesAndIgnoresPreset() throws {
    let preChangeSettingsBlob = Data(
        #"{"durations":{"focusMinutes":42,"shortBreakMinutes":7,"longBreakMinutes":20},"preset":"deep","autoStartNext":false,"soundOn":false,"hapticsOn":false}"#.utf8
    )

    let settings = try JSONDecoder().decode(TimerSettings.self, from: preChangeSettingsBlob)

    #expect(settings.durations == PhaseDurations(focusSeconds: 42 * 60, shortBreakSeconds: 7 * 60, longBreakSeconds: 20 * 60))
    #expect(settings.sessionsPerCycle == TimerSettings.classicSessionsPerCycle)
    #expect(!settings.autoStartBreaks)
    #expect(!settings.autoStartFocus)
    #expect(settings.longBreakEnabled)
    #expect(settings.soundOn == false)
    #expect(settings.hapticsOn == false)
    #expect(settings.respectSilentMode)
}

@Test(arguments: [
    (#"{"autoStartNext":true}"#, true),
    (#"{"autoStartNext":false}"#, false),
    (#"{}"#, true)
])
@MainActor
func legacyAutoStartSettingMigratesToBothNewSettings(json: String, expected: Bool) throws {
    let settings = try JSONDecoder().decode(TimerSettings.self, from: Data(json.utf8))

    #expect(settings.autoStartBreaks == expected)
    #expect(settings.autoStartFocus == expected)
}

@Test
@MainActor
func newAutoStartSettingsOverrideTheLegacyValueIndependently() throws {
    let json = Data(#"{"autoStartNext":false,"autoStartBreaks":true,"autoStartFocus":false}"#.utf8)

    let settings = try JSONDecoder().decode(TimerSettings.self, from: json)

    #expect(settings.autoStartBreaks)
    #expect(!settings.autoStartFocus)
}

@Test
@MainActor
func preEditableSettingsBlobLoadsThroughUserDefaultsStore() throws {
    let suite = "PassataTests.LegacyEditableDurations." + UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let key = "timer-settings"
    defaults.set(
        Data(#"{"durations":{"focusMinutes":42,"shortBreakMinutes":7,"longBreakMinutes":20},"preset":"deep"}"#.utf8),
        forKey: key
    )

    let store = TimerSettingsStore(persister: UserDefaultsJSONStore<TimerSettings>(defaults: defaults, key: key))

    #expect(store.settings.durations == PhaseDurations(focusSeconds: 2_520, shortBreakSeconds: 420, longBreakSeconds: 1_200))
    #expect(store.settings.sessionsPerCycle == TimerSettings.classicSessionsPerCycle)
}

@Test(arguments: ["dusk", "ocean"])
@MainActor
func legacyColourThemeIsIgnoredWhileOtherSettingsArePreserved(_ legacyTheme: String) throws {
    let suite = "PassataTests.LegacyColourTheme." + UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let key = "timer-settings"
    let data = try JSONSerialization.data(withJSONObject: [
        "durations": ["focusSeconds": 2_520, "shortBreakSeconds": 480, "longBreakSeconds": 1_200],
        "sessionsPerCycle": 5,
        "autoStartBreaks": false,
        "autoStartFocus": true,
        "longBreakEnabled": false,
        "colourTheme": legacyTheme,
        "backgroundMotion": "gentle",
        "keepScreenAwake": true,
        "soundOn": false,
        "hapticsOn": false,
        "respectSilentMode": false
    ])
    defaults.set(data, forKey: key)

    let store = TimerSettingsStore(persister: UserDefaultsJSONStore<TimerSettings>(defaults: defaults, key: key))

    #expect(store.settings.durations == PhaseDurations(focusSeconds: 2_520, shortBreakSeconds: 480, longBreakSeconds: 1_200))
    #expect(store.settings.sessionsPerCycle == 5)
    #expect(!store.settings.autoStartBreaks)
    #expect(store.settings.autoStartFocus)
    #expect(!store.settings.longBreakEnabled)
    #expect(store.settings.backgroundMotion == .gentle)
    #expect(store.settings.keepScreenAwake)
    #expect(!store.settings.soundOn)
    #expect(!store.settings.hapticsOn)
    #expect(!store.settings.respectSilentMode)
}

@Test
@MainActor
func legacyDurationsAreClampedAfterConversion() throws {
    let oldSettings = Data(#"{"durations":{"focusMinutes":250,"shortBreakMinutes":0,"longBreakMinutes":20},"preset":"classic"}"#.utf8)

    let settings = try JSONDecoder().decode(TimerSettings.self, from: oldSettings)

    #expect(settings.durations.focusSeconds == DurationBounds.focus.upperBound)
    #expect(settings.durations.shortBreakSeconds == DurationBounds.shortBreak.lowerBound)
    #expect(settings.durations.longBreakSeconds == 20 * 60)
}

@Test
@MainActor
func sessionsPerCycleIsClampedWhenDecoded() throws {
    let outOfRangeValues = [(0, DurationBounds.sessionsPerCycle.lowerBound),
                            (13, DurationBounds.sessionsPerCycle.upperBound)]
    for (storedValue, expectedValue) in outOfRangeValues {
        let settings = try JSONDecoder().decode(
            TimerSettings.self,
            from: Data("{\"sessionsPerCycle\":\(storedValue)}".utf8)
        )

        #expect(settings.sessionsPerCycle == expectedValue)
    }
}

@Test
@MainActor
func timerSettingsEncodingRoundTrips() throws {
    var expected = TimerSettings()
    expected.durations = PhaseDurations(focusSeconds: 2_522, shortBreakSeconds: 445, longBreakSeconds: 1_202)
    expected.sessionsPerCycle = 7
    expected.autoStartBreaks = false
    expected.autoStartFocus = true
    expected.longBreakEnabled = false
    expected.backgroundMotion = .gentle
    expected.keepScreenAwake = true
    expected.soundOn = false
    expected.hapticsOn = false

    let encoded = try JSONEncoder().encode(expected)
    let object = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
    let decoded = try JSONDecoder().decode(TimerSettings.self, from: encoded)

    #expect(decoded == expected)
    #expect(object["autoStartNext"] == nil)
}

@Test
@MainActor
func everyMissingTimerSettingsFieldDefaultsIndependently() throws {
    let json = Data(#"{"durations":{"focusSeconds":2520,"shortBreakSeconds":420,"longBreakSeconds":1200},"sessionsPerCycle":6,"autoStartBreaks":false,"autoStartFocus":false,"longBreakEnabled":false,"soundOn":false,"hapticsOn":false,"respectSilentMode":false}"#.utf8)
    let decoder = JSONDecoder()
    let defaults = TimerSettings()
    let originalObject = try #require(JSONSerialization.jsonObject(with: json) as? [String: Any])

    let topLevelCases: [(String, (inout TimerSettings) -> Void)] = [
        ("sessionsPerCycle", { $0.sessionsPerCycle = defaults.sessionsPerCycle }),
        ("autoStartBreaks", { $0.autoStartBreaks = defaults.autoStartBreaks }),
        ("autoStartFocus", { $0.autoStartFocus = defaults.autoStartFocus }),
        ("longBreakEnabled", { $0.longBreakEnabled = defaults.longBreakEnabled }),
        ("backgroundMotion", { $0.backgroundMotion = defaults.backgroundMotion }),
        ("keepScreenAwake", { $0.keepScreenAwake = defaults.keepScreenAwake }),
        ("soundOn", { $0.soundOn = defaults.soundOn }),
        ("hapticsOn", { $0.hapticsOn = defaults.hapticsOn }),
        ("respectSilentMode", { $0.respectSilentMode = defaults.respectSilentMode }),
        ("durations", { $0.durations = defaults.durations })
    ]

    for (key, applyDefault) in topLevelCases {
        var object = originalObject
        object.removeValue(forKey: key)
        let actual = try decoder.decode(TimerSettings.self, from: JSONSerialization.data(withJSONObject: object))
        var expected = try decoder.decode(TimerSettings.self, from: json)
        applyDefault(&expected)
        #expect(actual == expected)
    }

    for key in ["focusSeconds", "shortBreakSeconds", "longBreakSeconds"] {
        var object = originalObject
        var durations = try #require(object["durations"] as? [String: Any])
        durations.removeValue(forKey: key)
        object["durations"] = durations
        let actual = try decoder.decode(TimerSettings.self, from: JSONSerialization.data(withJSONObject: object))
        var expected = try decoder.decode(TimerSettings.self, from: json)
        switch key {
        case "focusSeconds": expected.durations.focusSeconds = defaults.durations.focusSeconds
        case "shortBreakSeconds": expected.durations.shortBreakSeconds = defaults.durations.shortBreakSeconds
        case "longBreakSeconds": expected.durations.longBreakSeconds = defaults.durations.longBreakSeconds
        default: Issue.record("Unexpected duration key: \(key)")
        }
        #expect(actual == expected)
    }
}

@Test
@MainActor
func unknownBackgroundMotionUsesTheDefault() throws {
    let settings = try JSONDecoder().decode(
        TimerSettings.self,
        from: Data(#"{"backgroundMotion":"unknown-motion"}"#.utf8)
    )

    #expect(settings.backgroundMotion == TimerSettings().backgroundMotion)
}

@Test(arguments: [
    "not stored as Data",
    Data("not JSON".utf8)
] as [any Sendable])
@MainActor
func malformedSettingsArePreservedAndCanBeReplacedByAnOrdinarySave(_ value: any Sendable) throws {
    let suite = "PassataTests.SettingsCorruption." + UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let key = "timer-settings"
    defaults.set(value, forKey: key)
    let persister = UserDefaultsJSONStore<TimerSettings>(defaults: defaults, key: key)
    let store = TimerSettingsStore(persister: persister)

    store.setSoundOn(false)

    let archived = try #require(defaults.object(forKey: key + ".unreadable"))
    #expect((archived as? Data) == (value as? Data))
    #expect((archived as? String) == (value as? String))
    let replacement = try #require(defaults.data(forKey: key))
    let decoded = try JSONDecoder().decode(TimerSettings.self, from: replacement)
    #expect(decoded.soundOn == false)
    #expect(decoded.durations == .classic)
    #expect(decoded.sessionsPerCycle == TimerSettings.classicSessionsPerCycle)
    #expect(decoded.autoStartBreaks)
    #expect(decoded.autoStartFocus)
    #expect(decoded.hapticsOn)
}
