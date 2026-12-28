import Foundation

struct UserDefaultsTimerStateStore: TimerStatePersisting {
    private let storage: UserDefaultsJSONStore<TimerSnapshot>

    init(defaults: UserDefaults = .standard, key: String = "app.passata.timer-state") {
        storage = UserDefaultsJSONStore(defaults: defaults, key: key)
    }

    func load() -> TimerSnapshot? { storage.load() }

    func save(_ snapshot: TimerSnapshot) { storage.save(snapshot) }
}
