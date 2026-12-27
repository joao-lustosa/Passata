import Foundation

nonisolated enum RenderState: Codable, Hashable {
    case running(phaseStart: Date, phaseEnd: Date)
    case idle(phaseDurationSeconds: Int)
    case paused(remainingSeconds: Int, phaseDurationSeconds: Int)
    case complete

    var staticProgress: Double {
        switch self {
        case .complete: 0
        case .idle: 1
        case let .paused(remaining, duration):
            duration > 0 ? Double(remaining) / Double(duration) : 0
        case .running: 0
        }
    }
}
