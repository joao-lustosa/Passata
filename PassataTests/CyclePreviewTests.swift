import Testing
@testable import Passata

@Test(arguments: [true, false])
@MainActor
func cyclePreviewFollowsRulesAndTotalsItsSegments(longBreakEnabled: Bool) {
    var settings = TimerSettings()
    settings.longBreakEnabled = longBreakEnabled
    let preview = CyclePreview(settings: settings)
    let expectedPhases: [Phase] = longBreakEnabled
        ? [.focus, .shortBreak, .focus, .shortBreak, .focus, .shortBreak, .focus, .longBreak]
        : [.focus, .shortBreak, .focus, .shortBreak, .focus, .shortBreak, .focus, .shortBreak]
    let expectedTotal = longBreakEnabled ? 7_800 : 7_200

    #expect(preview.segments == expectedPhases)
    #expect(preview.totalSeconds == expectedTotal)
}

@Test
@MainActor
func oneSessionCyclePreviewUsesTheConfiguredLongBreakRule() {
    var settings = TimerSettings()
    settings.sessionsPerCycle = 1

    #expect(CyclePreview(settings: settings).segments == [.focus, .longBreak])

    settings.longBreakEnabled = false
    #expect(CyclePreview(settings: settings).segments == [.focus, .shortBreak])
}

@Test
@MainActor
func cyclePreviewSegmentsKeepMinimumWidthsAndFitTheirRow() {
    var settings = TimerSettings()
    settings.sessionsPerCycle = DurationBounds.sessionsPerCycle.upperBound
    settings.durations = PhaseDurations(focusSeconds: 10_800, shortBreakSeconds: 30, longBreakSeconds: 30)
    let preview = CyclePreview(settings: settings)
    let widths = preview.segmentWidths(availableWidth: 344, spacing: 4, minimumWidth: 8)

    #expect(widths.count == preview.segments.count)
    #expect(widths.allSatisfy { $0 >= 8 })
    #expect(abs(widths.reduce(0, +) + 4 * Double(widths.count - 1) - 344) < 0.001)
}
