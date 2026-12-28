import Observation

struct PendingDurationChange {
    let phase: Phase
    let isResetToDefaults: Bool
    let apply: (inout TimerSettings) -> Void
}

private enum DurationChangeDecision {
    case applyToNextSession
    case restartCurrentPhase
}

private struct RememberedDurationChange {
    let phase: Phase
    let phaseOccurrenceID: Int
    let decision: DurationChangeDecision
}

enum DurationChangeRule {
    static func requiresConfirmation(
        changing phase: Phase,
        to newSeconds: Int,
        enginePhase: Phase,
        status: RunStatus,
        capturedDuration: Int,
        hasRememberedDecision: Bool = false
    ) -> Bool {
        guard !hasRememberedDecision,
              status == .running || status == .paused,
              phase == enginePhase else { return false }
        return newSeconds != capturedDuration
    }
}

@Observable final class TimerSettingsStore: DurationProviding {
    private(set) var settings: TimerSettings
    private(set) var pendingDurationChange: PendingDurationChange?
    var onNotificationChoicesChanged: ((PhaseNotificationChoices) -> Void)?
    // The composition root creates the store before TimerEngine, then assigns this reference.
    weak var engine: TimerEngine?

    private let persister: any SettingsPersisting
    private var rememberedDurationChange: RememberedDurationChange?

    init(
        persister: any SettingsPersisting = UserDefaultsSettingsStore(),
        engine: TimerEngine? = nil
    ) {
        self.persister = persister
        settings = persister.load() ?? TimerSettings()
        self.engine = engine
    }

    func duration(for phase: Phase) -> Int {
        settings.durations.seconds(for: phase)
    }

    var sessionsPerCycle: Int { settings.sessionsPerCycle }

    var cycleRules: CycleRules {
        CycleRules(
            sessionsPerCycle: settings.sessionsPerCycle,
            longBreakEnabled: settings.longBreakEnabled,
            autoStartBreaks: settings.autoStartBreaks,
            autoStartFocus: settings.autoStartFocus
        )
    }

    func adjustDuration(
        _ keyPath: WritableKeyPath<PhaseDurations, Int>,
        delta: Int,
        in range: ClosedRange<Int>,
        affecting phase: Phase
    ) {
        let currentValue = settings.durations[keyPath: keyPath]
        let adjustment = currentValue.addingReportingOverflow(delta)
        let adjustedValue = adjustment.overflow ? (delta < 0 ? Int.min : Int.max) : adjustment.partialValue
        let value = adjustedValue.clamped(to: range)
        requestDurationChange(affecting: phase, newSeconds: value) { settings in
            settings.durations[keyPath: keyPath] = value
        }
    }

    @discardableResult
    func typeDuration(_ text: String, affecting phase: Phase) -> Bool {
        guard let seconds = DurationInputParsing.seconds(from: text, bounds: bounds(for: phase)) else { return false }
        requestDurationChange(affecting: phase, newSeconds: seconds) { settings in
            settings.durations[keyPath: phase.durationsKeyPath] = seconds
        }
        return true
    }

    func adjustSessionsPerCycle(by delta: Int) {
        let adjustment = settings.sessionsPerCycle.addingReportingOverflow(delta)
        settings.sessionsPerCycle = (adjustment.overflow ? (delta < 0 ? Int.min : Int.max) : adjustment.partialValue)
            .clamped(to: DurationBounds.sessionsPerCycle)
        persistAndReanchor()
    }

    @discardableResult
    func typeSessionsPerCycle(_ text: String) -> Bool {
        guard let value = DurationInputParsing.sessionsPerCycle(from: text, bounds: DurationBounds.sessionsPerCycle) else {
            return false
        }
        settings.sessionsPerCycle = value
        persistAndReanchor()
        return true
    }

    func resetToDefaults() {
        let defaults = TimerSettings()
        let decision = engine.flatMap { rememberedDecision(for: $0.phase) }
        if let engine,
           DurationChangeRule.requiresConfirmation(
            changing: engine.phase,
            to: PhaseDurations.classic.seconds(for: engine.phase),
            enginePhase: engine.phase,
            status: engine.status,
            capturedDuration: engine.currentPhaseDuration,
            hasRememberedDecision: decision != nil
           ) {
            pendingDurationChange = PendingDurationChange(phase: engine.phase, isResetToDefaults: true) { settings in
                settings = defaults
            }
            return
        }

        let previousNotificationChoices = settings.notificationChoices
        settings = defaults
        persistAndReanchor(syncIdlePhase: engine?.phase, decision: decision)
        notifyIfNotificationChoicesChanged(from: previousNotificationChoices)
    }

    func resolvePendingDurationChange(restartCurrentPhase: Bool) {
        guard let pending = pendingDurationChange else { return }
        let decision: DurationChangeDecision = restartCurrentPhase ? .restartCurrentPhase : .applyToNextSession
        if let engine,
           engine.phase == pending.phase,
           engine.status == .running || engine.status == .paused {
            rememberedDurationChange = RememberedDurationChange(
                phase: pending.phase,
                phaseOccurrenceID: engine.phaseOccurrenceID,
                decision: decision
            )
        }
        let previousNotificationChoices = settings.notificationChoices
        var updated = settings
        pending.apply(&updated)
        settings = updated
        persister.save(settings)
        notifyIfNotificationChoicesChanged(from: previousNotificationChoices)
        updateEngineAfterDurationChange(for: pending.phase, decision: decision)
        pendingDurationChange = nil
    }

    func cancelPendingDurationChange() {
        pendingDurationChange = nil
    }

    func setSoundOn(_ enabled: Bool) {
        guard settings.soundOn != enabled else { return }
        settings.soundOn = enabled
        persister.save(settings)
    }

    func setHapticsOn(_ enabled: Bool) {
        guard settings.hapticsOn != enabled else { return }
        settings.hapticsOn = enabled
        persister.save(settings)
    }

    func setRespectSilentMode(_ enabled: Bool) {
        guard settings.respectSilentMode != enabled else { return }
        settings.respectSilentMode = enabled
        persister.save(settings)
    }

    func setNotificationsEnabled(_ enabled: Bool, for kind: PhaseNotificationKind) {
        guard settings.notificationChoices.isEnabled(for: kind) != enabled else { return }
        let previousChoices = settings.notificationChoices
        settings.notificationChoices.setEnabled(enabled, for: kind)
        persister.save(settings)
        notifyIfNotificationChoicesChanged(from: previousChoices)
    }

    func setAutoStartBreaks(_ enabled: Bool) {
        guard settings.autoStartBreaks != enabled else { return }
        settings.autoStartBreaks = enabled
        persistCycleRuleChange()
    }

    func setAutoStartFocus(_ enabled: Bool) {
        guard settings.autoStartFocus != enabled else { return }
        settings.autoStartFocus = enabled
        persistCycleRuleChange()
    }

    func setLongBreakEnabled(_ enabled: Bool) {
        guard settings.longBreakEnabled != enabled else { return }
        settings.longBreakEnabled = enabled
        persistCycleRuleChange()
    }

    func setBackgroundMotion(_ motion: BackgroundMotion) {
        guard settings.backgroundMotion != motion else { return }
        settings.backgroundMotion = motion
        persister.save(settings)
    }

    func setKeepScreenAwake(_ enabled: Bool) {
        guard settings.keepScreenAwake != enabled else { return }
        settings.keepScreenAwake = enabled
        persister.save(settings)
    }

    private func notifyIfNotificationChoicesChanged(from previousChoices: PhaseNotificationChoices) {
        guard settings.notificationChoices != previousChoices else { return }
        onNotificationChoicesChanged?(settings.notificationChoices)
    }

    private func persistCycleRuleChange() {
        persister.save(settings)
        engine?.cancelPendingAutomaticAdvanceIfDisabled()
        if engine?.status == .running { engine?.reanchorSchedule() }
    }

    private func requestDurationChange(
        affecting phase: Phase,
        newSeconds: Int,
        apply: @escaping (inout TimerSettings) -> Void
    ) {
        let decision = rememberedDecision(for: phase)
        if let engine,
           DurationChangeRule.requiresConfirmation(
            changing: phase,
            to: newSeconds,
            enginePhase: engine.phase,
            status: engine.status,
            capturedDuration: engine.currentPhaseDuration,
            hasRememberedDecision: decision != nil
           ) {
            pendingDurationChange = PendingDurationChange(phase: phase, isResetToDefaults: false, apply: apply)
            return
        }

        applyChange(affecting: phase, decision: decision, apply: apply)
    }

    private func applyChange(
        affecting phase: Phase,
        decision: DurationChangeDecision?,
        apply: (inout TimerSettings) -> Void
    ) {
        var updated = settings
        apply(&updated)
        settings = updated
        persister.save(settings)
        updateEngineAfterDurationChange(for: phase, decision: decision)
    }

    private func persistAndReanchor(
        syncIdlePhase phase: Phase? = nil,
        decision: DurationChangeDecision? = nil
    ) {
        persister.save(settings)
        engine?.cancelPendingAutomaticAdvanceIfDisabled()
        updateEngineAfterDurationChange(for: phase, decision: decision)
    }

    private func syncIdleDuration(for phase: Phase) {
        engine?.syncIdleDuration(ifCurrentPhaseIs: phase, seconds: duration(for: phase))
    }

    private func rememberedDecision(for phase: Phase) -> DurationChangeDecision? {
        guard let engine,
              engine.phase == phase,
              engine.status == .running || engine.status == .paused,
              let rememberedDurationChange,
              rememberedDurationChange.phase == phase,
              rememberedDurationChange.phaseOccurrenceID == engine.phaseOccurrenceID else {
            return nil
        }
        return rememberedDurationChange.decision
    }

    private func updateEngineAfterDurationChange(for phase: Phase?, decision: DurationChangeDecision?) {
        if let phase { syncIdleDuration(for: phase) }
        guard let engine else { return }

        if let phase,
           phase == engine.phase,
           engine.status == .running || engine.status == .paused,
           let decision {
            switch decision {
            case .applyToNextSession:
                if engine.status == .running { engine.reanchorSchedule() }
            case .restartCurrentPhase:
                engine.restartCurrentPhase()
            }
        } else if engine.status == .running {
            engine.reanchorSchedule()
        }
    }

    private func bounds(for phase: Phase) -> ClosedRange<Int> {
        switch phase {
        case .focus: DurationBounds.focus
        case .shortBreak: DurationBounds.shortBreak
        case .longBreak: DurationBounds.longBreak
        }
    }
}
