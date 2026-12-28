import Foundation
@testable import Passata

@MainActor
final class TestDateProvider: DateProviding {
    var now: Date

    init(now: Date = Date(timeIntervalSinceReferenceDate: 100)) {
        self.now = now
    }
}

@MainActor
final class TestDurationProvider: DurationProviding {
    var cycleRules: CycleRules
    private let durations: PhaseDurations

    var autoStartNext: Bool {
        get { cycleRules.autoStartBreaks && cycleRules.autoStartFocus }
        set {
            cycleRules = CycleRules(
                sessionsPerCycle: cycleRules.sessionsPerCycle,
                longBreakEnabled: cycleRules.longBreakEnabled,
                autoStartBreaks: newValue,
                autoStartFocus: newValue
            )
        }
    }

    init(
        autoStartNext: Bool = true,
        durations: PhaseDurations = PhaseDurations(focusSeconds: 120, shortBreakSeconds: 60, longBreakSeconds: 180)
    ) {
        cycleRules = CycleRules(
            sessionsPerCycle: TimerSettings.classicSessionsPerCycle,
            autoStartBreaks: autoStartNext,
            autoStartFocus: autoStartNext
        )
        self.durations = durations
    }

    init(
        cycleRules: CycleRules,
        durations: PhaseDurations = PhaseDurations(focusSeconds: 120, shortBreakSeconds: 60, longBreakSeconds: 180)
    ) {
        self.cycleRules = cycleRules
        self.durations = durations
    }

    convenience init(durations: PhaseDurations) {
        self.init(cycleRules: CycleRules(sessionsPerCycle: TimerSettings.classicSessionsPerCycle), durations: durations)
    }

    func duration(for phase: Phase) -> Int {
        durations.seconds(for: phase)
    }
}

@MainActor
final class TestTimerStateStore {
    var snapshot: TimerSnapshot?
    var latest: TimerSnapshot? { snapshot }

    init(snapshot: TimerSnapshot? = nil) {
        self.snapshot = snapshot
    }

    func load() -> TimerSnapshot? { snapshot }
    func save(_ snapshot: TimerSnapshot) { self.snapshot = snapshot }
}

extension TestTimerStateStore: @MainActor ValuePersisting<TimerSnapshot> {}

@MainActor
func timerSnapshot(
    phase: Phase,
    status: RunStatus,
    sessionIndex: Int,
    endDate: Date?,
    pausedRemaining: TimeInterval?,
    phaseDuration: Int? = nil
) -> TimerSnapshot {
    TimerSnapshot(
        phase: phase,
        status: status,
        sessionIndex: sessionIndex,
        endDate: endDate,
        pausedRemaining: pausedRemaining,
        phaseDuration: phaseDuration
    )
}

func timerSyncState(
    phase: Phase,
    sessionIndex: Int,
    render: RenderState,
    cycleRules: CycleRules = CycleRules(sessionsPerCycle: TimerSettings.classicSessionsPerCycle),
    upcomingBoundaries: [PhaseBoundary] = []
) -> TimerSyncState {
    TimerSyncState(
        phase: phase,
        sessionIndex: sessionIndex,
        render: render,
        cycleRules: cycleRules,
        upcomingBoundaries: upcomingBoundaries
    )
}

@MainActor
func timerSyncSchedule(
    startingPhase: Phase,
    sessionIndex: Int,
    firstPhaseEnd: Date,
    rules: CycleRules = CycleRules(sessionsPerCycle: TimerSettings.classicSessionsPerCycle),
    durations: PhaseDurations = .classic
) -> PhaseSchedule {
    PhaseSchedule(
        startingPhase: startingPhase,
        sessionIndex: sessionIndex,
        firstPhaseEnd: firstPhaseEnd,
        rules: rules,
        durations: durations
    )
}
