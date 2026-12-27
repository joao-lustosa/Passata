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
    let availableWidth = 344.0
    let spacing = 4.0
    let preview = CyclePreview(settings: settings)
    let widths = preview.segmentWidths(availableWidth: availableWidth, spacing: spacing, minimumWidth: 8)
    let segmentWidthTotal = widths.reduce(0, +)
    let spacingWidthTotal = spacing * Double(widths.count - 1)
    let rowWidth = segmentWidthTotal + spacingWidthTotal

    #expect(widths.count == preview.segments.count)
    #expect(widths.allSatisfy { $0 >= 8 })
    #expect(abs(rowWidth - availableWidth) < 0.001)
}
