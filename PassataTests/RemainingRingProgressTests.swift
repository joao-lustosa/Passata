import Testing
@testable import Passata

@Test
func remainingRingStartsFullAndDrainsToEmpty() {
    #expect(RemainingRingProgress.fraction(remainingSeconds: 120, phaseDurationSeconds: 120) == 1)
    #expect(RemainingRingProgress.fraction(remainingSeconds: 60, phaseDurationSeconds: 120) == 0.5)
    #expect(RemainingRingProgress.fraction(remainingSeconds: 0, phaseDurationSeconds: 120) == 0)
    #expect(RemainingRingProgress.fraction(remainingSeconds: 30, phaseDurationSeconds: 0) == 0)
    #expect(RemainingRingProgress.fraction(remainingSeconds: 150, phaseDurationSeconds: 120) == 1)
    #expect(RemainingRingProgress.fraction(remainingSeconds: -5, phaseDurationSeconds: 120) == 0)
}
