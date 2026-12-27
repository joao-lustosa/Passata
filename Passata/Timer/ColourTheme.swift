nonisolated enum ColourTheme: String, Codable, CaseIterable, Sendable {
    case tomato
    case dusk
    case ocean

    var displayName: String {
        switch self {
        case .tomato: "Tomato"
        case .dusk: "Dusk"
        case .ocean: "Ocean"
        }
    }
}
