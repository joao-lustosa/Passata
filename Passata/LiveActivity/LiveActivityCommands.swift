#if canImport(ActivityKit) && canImport(AppIntents) && !os(macOS) && !os(visionOS)
import ActivityKit
import AppIntents

nonisolated struct LiveActivityCommands: Sendable {
    private let handler: @Sendable (TimerCardCommand, String, Int) async -> Void

    init(handler: @escaping @Sendable (TimerCardCommand, String, Int) async -> Void) {
        self.handler = handler
    }

    func perform(_ command: TimerCardCommand, phaseIdentifier: String, sessionIndex: Int) async {
        await handler(command, phaseIdentifier, sessionIndex)
    }
}

struct PauseTimerIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Pause"
    static let isDiscoverable = false

    @Parameter(title: "Phase") private var phaseIdentifier: String
    @Parameter(title: "Session") private var sessionIndex: Int
    @Dependency private var commands: LiveActivityCommands

    init() {}

    init(phase: Phase, sessionIndex: Int) {
        phaseIdentifier = phase.rawValue
        self.sessionIndex = sessionIndex
    }

    func perform() async throws -> some IntentResult {
        await commands.perform(.pause, phaseIdentifier: phaseIdentifier, sessionIndex: sessionIndex)
        return .result()
    }
}

struct ResumeTimerIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Resume"
    static let isDiscoverable = false

    @Parameter(title: "Phase") private var phaseIdentifier: String
    @Parameter(title: "Session") private var sessionIndex: Int
    @Dependency private var commands: LiveActivityCommands

    init() {}

    init(phase: Phase, sessionIndex: Int) {
        phaseIdentifier = phase.rawValue
        self.sessionIndex = sessionIndex
    }

    func perform() async throws -> some IntentResult {
        await commands.perform(.resume, phaseIdentifier: phaseIdentifier, sessionIndex: sessionIndex)
        return .result()
    }
}

struct SkipPhaseIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Skip to the next phase"
    static let isDiscoverable = false

    @Parameter(title: "Phase") private var phaseIdentifier: String
    @Parameter(title: "Session") private var sessionIndex: Int
    @Dependency private var commands: LiveActivityCommands

    init() {}

    init(phase: Phase, sessionIndex: Int) {
        phaseIdentifier = phase.rawValue
        self.sessionIndex = sessionIndex
    }

    func perform() async throws -> some IntentResult {
        await commands.perform(.skip, phaseIdentifier: phaseIdentifier, sessionIndex: sessionIndex)
        return .result()
    }
}
#endif
