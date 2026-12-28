import Foundation

@MainActor protocol ValuePersisting<Value> {
    associatedtype Value: Codable

    func load() -> Value?
    func save(_ value: Value)
}

struct UserDefaultsJSONStore<Value: Codable>: ValuePersisting {
    private let defaults: UserDefaults
    private let key: String

    init(defaults: UserDefaults, key: String) {
        self.defaults = defaults
        self.key = key
    }

    func load() -> Value? {
        guard let object = defaults.object(forKey: key) else { return nil }
        do {
            guard let data = object as? Data else {
                throw DecodingError.typeMismatch(
                    Data.self,
                    .init(codingPath: [], debugDescription: "Stored value is not Data")
                )
            }
            return try JSONDecoder().decode(Value.self, from: data)
        } catch {
            defaults.set(object, forKey: key + ".unreadable")
            #if DEBUG
            print("Passata: \(key) present but undecodable (\(error)); moved aside, running on defaults.")
            #endif
            return nil
        }
    }

    func save(_ value: Value) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        defaults.set(data, forKey: key)
    }
}
