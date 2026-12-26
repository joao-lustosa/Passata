nonisolated enum RemainingRingProgress {
    static func fraction(remainingSeconds: Int, phaseDurationSeconds: Int) -> Double {
        guard phaseDurationSeconds > 0 else { return 0 }
        return min(1, max(0, Double(remainingSeconds) / Double(phaseDurationSeconds)))
    }
}
