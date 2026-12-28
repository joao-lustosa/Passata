import Foundation

protocol SettingsPersisting {
    func load() -> TimerSettings?
    func save(_ settings: TimerSettings)
}

struct UserDefaultsSettingsStore: SettingsPersisting {
    private let storage: UserDefaultsJSONStore<TimerSettings>

    init(defaults: UserDefaults = .standard, key: String = "app.passata.timer-settings") {
        storage = UserDefaultsJSONStore(defaults: defaults, key: key)
    }

    func load() -> TimerSettings? { storage.load() }

    func save(_ settings: TimerSettings) { storage.save(settings) }
}
