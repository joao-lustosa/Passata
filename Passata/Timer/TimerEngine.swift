import Foundation
import Observation

@Observable final class TimerEngine {
    private(set) var phase: Phase
    @ObservationIgnored private(set) var phaseOccurrenceID = 0
    private(set) var state: TimerRunState
    var status: RunStatus {
        switch state {
        case .idle: .idle
        case .running: .running
        case .paused: .paused
        case .complete: .complete
        }
    }
    private(set) var sessionIndex: Int
    var cycleRules: CycleRules { durationProvider.cycleRules }
    var sessionsPerCycle: Int { cycleRules.sessionsPerCycle }
    // Stored so the macOS no-window timer loop triggers observation updates.
    private(set) var remainingSeconds: Int
    private(set) var controlFeedbackToken = 0
    private(set) var isAutoAdvancePending = false
    @ObservationIgnored private var pendingAutoAdvanceEndDate: Date?
    var onPhaseCompleted: (() -> Void)?
    enum TransitionKind { case started, resumed, paused, completed, skipped, startedNext, reset, reconciled, reanchored }
    var onStateChange: ((_ phase: Phase, _ sessionIndex: Int, _ render: RenderState, _ kind: TransitionKind) -> Void)?

    @ObservationIgnored
    private var autoAdvanceTask: Task<Void, Never>?
    private let durationProvider: any DurationProviding
    private let dateProvider: any DateProviding
    private let persister: any TimerStatePersisting
    private let autoAdvanceDelay: any AutoAdvanceDelaying
    private let completionLatenessTolerance: TimeInterval = 2

    init(
        durationProvider: any DurationProviding,
        dateProvider: any DateProviding = SystemDateProvider(),
        persister: any TimerStatePersisting = UserDefaultsTimerStateStore(),
        autoAdvanceDelay: any AutoAdvanceDelaying = SystemAutoAdvanceDelay(),
        onPhaseCompleted: (() -> Void)? = nil,
        onStateChange: ((_ phase: Phase, _ sessionIndex: Int, _ render: RenderState, _ kind: TransitionKind) -> Void)? = nil
    ) {
        self.durationProvider = durationProvider
        self.dateProvider = dateProvider
        self.persister = persister
        self.autoAdvanceDelay = autoAdvanceDelay
        self.onPhaseCompleted = onPhaseCompleted
        self.onStateChange = onStateChange

        if let snapshot = persister.load() {
            phase = snapshot.phase
            let fallbackDuration = durationProvider.duration(for: snapshot.phase)
            let timeRemaining: TimeInterval = snapshot.status == .paused
                ? (snapshot.pausedRemaining ?? 0)
                : max(0, (snapshot.endDate ?? .distantPast).timeIntervalSince(dateProvider.now))
            let phaseDuration = snapshot.phaseDuration ?? max(fallbackDuration, Int(timeRemaining.rounded(.up)))
            state = TimerRunState(
                status: snapshot.status,
                endDate: snapshot.endDate,
                pausedRemaining: snapshot.pausedRemaining,
                phaseDuration: phaseDuration
            )
            sessionIndex = snapshot.sessionIndex
            remainingSeconds = 0
            if state == .idle {
                remainingSeconds = durationProvider.duration(for: phase)
            } else {
                recomputeRemaining()
            }
            checkForCompletion()
            if snapshot.status == .complete,
               let pendingEndDate = snapshot.endDate,
               cycleRules.continuesAutomatically(after: phase, sessionIndex: sessionIndex) {
                pendingAutoAdvanceEndDate = pendingEndDate
                reconcileMissedPhases(from: pendingEndDate, through: dateProvider.now, emitsStateChange: false)
            }
        } else {
            phase = .focus
            state = .idle
            sessionIndex = 1
            remainingSeconds = durationProvider.duration(for: .focus)
        }
    }

    deinit { autoAdvanceTask?.cancel() }

    func start() {
        guard state == .idle else { return }
        recordControlAction()
        advancePhaseOccurrence()
        let phaseDuration = durationProvider.duration(for: phase)
        state = .running(phaseDuration: phaseDuration,
                         endDate: dateProvider.now.addingTimeInterval(TimeInterval(phaseDuration)))
        persist()
        emitStateChange(.started)
    }

    func resume() {
        _ = applyResume(recordsControlFeedback: true, emitsStateChange: true)
    }

    @discardableResult
    private func applyResume(recordsControlFeedback: Bool, emitsStateChange: Bool) -> Bool {
        guard case .paused(let phaseDuration, let remaining) = state else { return false }
        if recordsControlFeedback { recordControlAction() }
        state = .running(phaseDuration: phaseDuration,
                         endDate: dateProvider.now.addingTimeInterval(remaining))
        recomputeRemaining()
        persist()
        if emitsStateChange { emitStateChange(.resumed) }
        return true
    }

    func pause() {
        _ = applyPause(recordsControlFeedback: true, emitsStateChange: true)
    }

    @discardableResult
    private func applyPause(recordsControlFeedback: Bool, emitsStateChange: Bool) -> Bool {
        guard case .running(let phaseDuration, let endDate) = state else { return false }
        if recordsControlFeedback { recordControlAction() }
        state = .paused(phaseDuration: phaseDuration,
                        remaining: max(0, endDate.timeIntervalSince(dateProvider.now)))
        recomputeRemaining()
        persist()
        if emitsStateChange { emitStateChange(.paused) }
        return true
    }

    func togglePrimary() {
        switch status {
        case .idle: start()
        case .paused: resume()
        case .running: pause()
        case .complete: break
        }
    }

    func onReset() {
        guard state != .idle else { return }
        recordControlAction()
        cancelPendingAutoAdvance()
        advancePhaseOccurrence()
        let fullDuration = durationProvider.duration(for: phase)
        state = .idle
        remainingSeconds = fullDuration
        persist()
        emitStateChange(.reset)
    }

    func restartCycle() {
        recordControlAction()
        cancelPendingAutoAdvance()
        advancePhaseOccurrence()
        phase = .focus
        sessionIndex = 1
        state = .idle
        remainingSeconds = durationProvider.duration(for: .focus)
        persist()
        emitStateChange(.reset)
    }

    func onSkip() {
        _ = applySkip(recordsControlFeedback: true, emitsStateChange: true)
    }

    @discardableResult
    private func applySkip(recordsControlFeedback: Bool, emitsStateChange: Bool) -> Bool {
        if recordsControlFeedback { recordControlAction() }
        let startsNextPhase = (status == .running || status == .paused)
            && cycleRules.continuesAutomatically(after: phase, sessionIndex: sessionIndex)
        cancelPendingAutoAdvance()
        transitionToNextPhase(autoStart: startsNextPhase)
        if emitsStateChange { emitStateChange(startsNextPhase ? .startedNext : .skipped) }
        return true
    }

    func performCardCommand(
        _ command: TimerCardCommand,
        expectedPhase: Phase,
        expectedSession: Int
    ) {
        if case .running(_, let phaseEnd) = state, phaseEnd <= dateProvider.now {
            let now = dateProvider.now
            reconcileMissedPhases(from: phaseEnd, through: now, emitsStateChange: false)
        }

        if case .complete = state,
           let pendingEndDate = pendingAutoAdvanceEndDate,
           cycleRules.continuesAutomatically(after: phase, sessionIndex: sessionIndex) {
            cancelPendingAutoAdvance()
            reconcileMissedPhases(from: pendingEndDate, through: dateProvider.now, emitsStateChange: false)
        }

        guard phase == expectedPhase, sessionIndex == expectedSession else {
            emitCardCommandReconciliation()
            return
        }

        switch command {
        case .pause:
            _ = applyPause(recordsControlFeedback: false, emitsStateChange: false)
        case .resume:
            _ = applyResume(recordsControlFeedback: false, emitsStateChange: false)
        case .skip where status == .running || status == .paused:
            _ = applySkip(recordsControlFeedback: false, emitsStateChange: false)
        case .skip:
            break
        }

        emitCardCommandReconciliation()
    }

    private func emitCardCommandReconciliation() {
        let kind: TransitionKind = status == .running || status == .paused ? .reanchored : .reconciled
        emitStateChange(kind)
    }

    func onStartNext() {
        recordControlAction()
        cancelPendingAutoAdvance()
        transitionToNextPhase(autoStart: true)
        emitStateChange(.startedNext)
    }

    func skipUpcomingBreak() {
        guard status == .complete, phase == .focus else { return }
        recordControlAction()
        cancelPendingAutoAdvance()

        let breakPhase = phase.next(sessionIndex: sessionIndex, rules: cycleRules)
        let nextFocus = breakPhase.phase.next(
            sessionIndex: breakPhase.sessionIndex,
            rules: cycleRules
        )
        transitionToNextPhase(autoStart: cycleRules.autoStartFocus, destination: nextFocus)
        emitStateChange(cycleRules.autoStartFocus ? .startedNext : .skipped)
    }

    func recomputeRemaining() {
        switch state {
        case .running(_, let endDate):
            remainingSeconds = max(0, Int(ceil(endDate.timeIntervalSince(dateProvider.now))))
        case .paused(_, let remaining):
            remainingSeconds = max(0, Int(ceil(remaining)))
        case .idle, .complete:
            break
        }
    }

    func checkForCompletion() {
        let now = dateProvider.now
        guard case .running(_, let endDate) = state, endDate <= now else { return }

        guard now.timeIntervalSince(endDate) > completionLatenessTolerance else {
            completeLivePhase()
            return
        }

        reconcileMissedPhases(from: endDate, through: now)
    }

    private func completeLivePhase() {
        guard case .running(_, let phaseEndDate) = state else { return }
        advancePhaseOccurrence()
        remainingSeconds = 0
        state = .complete
        onPhaseCompleted?()
        scheduleAutoAdvanceIfNeeded(after: phaseEndDate)
        persist()
        emitStateChange(.completed)
    }

    private func reconcileMissedPhases(
        from firstBoundary: Date,
        through now: Date,
        emitsStateChange: Bool = true
    ) {
        advancePhaseOccurrence()
        var landedPhase = phase
        var landedSessionIndex = sessionIndex
        var boundary = firstBoundary
        var landedPhaseDuration = 0

        while true {
            guard cycleRules.continuesAutomatically(after: landedPhase, sessionIndex: landedSessionIndex) else { break }
            let next = landedPhase.next(sessionIndex: landedSessionIndex, rules: cycleRules)
            let nextDuration = durationProvider.duration(for: next.phase)
            let nextBoundary = boundary.addingTimeInterval(TimeInterval(nextDuration))
            landedPhase = next.phase
            landedSessionIndex = next.sessionIndex
            boundary = nextBoundary
            landedPhaseDuration = nextDuration
            if nextBoundary > now {
                break
            }
        }

        phase = landedPhase
        sessionIndex = landedSessionIndex
        if boundary > now {
            state = .running(phaseDuration: landedPhaseDuration, endDate: boundary)
            remainingSeconds = max(0, Int(ceil(boundary.timeIntervalSince(now))))
        } else {
            state = .complete
            remainingSeconds = 0
        }
        #if os(macOS)
        onPhaseCompleted?()
        #endif
        persist()
        if emitsStateChange { emitStateChange(.reconciled) }
    }

    var upcomingBoundaries: [PhaseBoundary] {
        guard case .running(_, let firstBoundary) = state else { return [] }

        var boundaries: [PhaseBoundary] = []
        var nextPhase = phase
        var nextSessionIndex = sessionIndex
        var boundary = firstBoundary

        while boundaries.count < 16 {
            boundaries.append(PhaseBoundary(phase: nextPhase, sessionIndex: nextSessionIndex, phaseEnd: boundary))
            guard cycleRules.continuesAutomatically(after: nextPhase, sessionIndex: nextSessionIndex) else { break }
            let next = nextPhase.next(sessionIndex: nextSessionIndex, rules: cycleRules)
            boundary = boundary.addingTimeInterval(TimeInterval(durationProvider.duration(for: next.phase)))
            nextPhase = next.phase
            nextSessionIndex = next.sessionIndex
        }

        return boundaries
    }

    func syncIdleDuration(ifCurrentPhaseIs phase: Phase, seconds: Int) {
        guard status == .idle, self.phase == phase else { return }
        remainingSeconds = seconds
    }

    var currentPhaseDuration: Int {
        switch state {
        case .running(let phaseDuration, _), .paused(let phaseDuration, _): phaseDuration
        case .idle, .complete: durationProvider.duration(for: phase)
        }
    }

    func restartCurrentPhase() {
        guard status == .running || status == .paused else { return }
        cancelPendingAutoAdvance()
        let phaseDuration = durationProvider.duration(for: phase)
        remainingSeconds = phaseDuration
        switch state {
        case .running:
            state = .running(phaseDuration: phaseDuration,
                             endDate: dateProvider.now.addingTimeInterval(TimeInterval(phaseDuration)))
        case .paused:
            state = .paused(phaseDuration: phaseDuration, remaining: TimeInterval(phaseDuration))
        case .idle, .complete:
            return
        }
        persist()
        emitStateChange(.reanchored)
    }

    func reanchorSchedule() {
        guard status == .running || status == .paused else { return }
        emitStateChange(.reanchored)
    }

    func cancelPendingAutomaticAdvanceIfDisabled() {
        guard isAutoAdvancePending,
              !cycleRules.continuesAutomatically(after: phase, sessionIndex: sessionIndex) else { return }
        cancelPendingAutoAdvance()
        persist()
    }

    private func transitionToNextPhase(
        autoStart: Bool,
        destination: (phase: Phase, sessionIndex: Int)? = nil,
        startDate: Date? = nil
    ) {
        pendingAutoAdvanceEndDate = nil
        advancePhaseOccurrence()
        let next = destination ?? phase.next(sessionIndex: sessionIndex, rules: cycleRules)
        phase = next.phase
        sessionIndex = next.sessionIndex
        let fullDuration = durationProvider.duration(for: phase)
        remainingSeconds = fullDuration
        state = autoStart
            ? .running(phaseDuration: fullDuration,
                       endDate: (startDate ?? dateProvider.now).addingTimeInterval(TimeInterval(fullDuration)))
            : .idle
        if case .running(_, let endDate) = state {
            remainingSeconds = max(0, Int(ceil(endDate.timeIntervalSince(dateProvider.now))))
        }
        persist()
    }

    private func emitStateChange(_ kind: TransitionKind) {
        onStateChange?(phase, sessionIndex, currentRenderState, kind)
    }

    private func advancePhaseOccurrence() {
        phaseOccurrenceID &+= 1
    }

    private func recordControlAction() {
        controlFeedbackToken &+= 1
    }

    var currentRenderState: RenderState {
        switch state {
        case .running(let phaseDuration, let phaseEnd):
            let phaseStart = phaseEnd.addingTimeInterval(-TimeInterval(phaseDuration))
            return .running(phaseStart: phaseStart, phaseEnd: phaseEnd)
        case .idle:
            return .idle(phaseDurationSeconds: durationProvider.duration(for: phase))
        case .paused(let phaseDuration, let remaining):
            return .paused(
                remainingSeconds: Int(ceil(remaining)),
                phaseDurationSeconds: phaseDuration
            )
        case .complete:
            return .complete
        }
    }

    private func scheduleAutoAdvanceIfNeeded(after phaseEndDate: Date) {
        guard cycleRules.continuesAutomatically(after: phase, sessionIndex: sessionIndex) else {
            cancelPendingAutoAdvance()
            return
        }
        cancelPendingAutoAdvance()
        isAutoAdvancePending = true
        pendingAutoAdvanceEndDate = phaseEndDate
        let delay = autoAdvanceDelay
        autoAdvanceTask = Task { [weak self, delay] in
            do {
                try await delay.wait()
            } catch {
                return
            }
            guard !Task.isCancelled, let self, self.status == .complete else { return }
            self.autoAdvanceTask = nil
            self.isAutoAdvancePending = false
            guard self.cycleRules.continuesAutomatically(after: self.phase, sessionIndex: self.sessionIndex) else {
                self.cancelPendingAutoAdvance()
                self.persist()
                self.emitStateChange(.completed)
                return
            }
            guard let phaseEndDate = self.pendingAutoAdvanceEndDate else { return }
            self.transitionToNextPhase(autoStart: true, startDate: phaseEndDate)
            self.emitStateChange(.startedNext)
        }
    }

    private func cancelPendingAutoAdvance() {
        autoAdvanceTask?.cancel()
        autoAdvanceTask = nil
        isAutoAdvancePending = false
        pendingAutoAdvanceEndDate = nil
    }

    private func persist() {
        let (status, endDate, pausedRemaining, phaseDuration) = state.snapshotFields
        persister.save(TimerSnapshot(
            phase: phase,
            status: status,
            sessionIndex: sessionIndex,
            endDate: endDate ?? pendingAutoAdvanceEndDate,
            pausedRemaining: pausedRemaining,
            phaseDuration: phaseDuration
        ))
    }
}
