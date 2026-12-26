#if canImport(ActivityKit) && canImport(AppIntents) && !os(macOS) && !os(visionOS)
import ActivityKit
import AppIntents
import Foundation

// ActivityKit imports update/end as @concurrent but does not declare Activity Sendable.
// This throwaway probe shares the existing publisher-side assumption across both targets.
extension Activity: @retroactive @unchecked Sendable {}

@MainActor
enum ScheduledLiveActivitySpikeLog {
    private static let fileName = "issue-28-live-activity-chain.log"

    static var text: String {
        (try? String(contentsOf: logURL, encoding: .utf8)) ?? ""
    }

    static var fileLocation: String { logURL.path }

    static func record(_ message: String) {
        let line = "\(Date.now.ISO8601Format())  \(message)\n"
        let updated = text + line
        do {
            try updated.write(to: logURL, atomically: true, encoding: .utf8)
        } catch {
            print("Issue 28 spike log write failed: \(error.localizedDescription)")
        }
    }

    private static var logURL: URL {
        URL.documentsDirectory.appending(path: fileName)
    }
}

nonisolated struct ScheduledSpikeCardPlan: Sendable {
    let first: ScheduledSpikePhase
    let second: ScheduledSpikePhase
}

nonisolated enum ScheduledSpikeChainPlan {
    static let sessionsPerCycle = 4
    static let phaseDuration: TimeInterval = 60
    static let phasesPerCard = 2

    static func makeCards(
        startAt start: Date,
        startingWith startingPhase: Phase = .focus,
        sessionIndex startingSessionIndex: Int = 1,
        firstPhaseDuration: TimeInterval = phaseDuration,
        cardCount: Int = 4
    ) -> [ScheduledSpikeCardPlan] {
        guard cardCount > 0 else { return [] }

        var phase = startingPhase
        var sessionIndex = startingSessionIndex
        var phaseStart = start
        var duration = max(1, firstPhaseDuration)
        var cards: [ScheduledSpikeCardPlan] = []
        cards.reserveCapacity(cardCount)

        for _ in 0..<cardCount {
            let firstEnd = phaseStart.addingTimeInterval(duration)
            let first = ScheduledSpikePhase(
                phase: phase,
                sessionIndex: sessionIndex,
                phaseStart: phaseStart,
                phaseEnd: firstEnd
            )
            let secondTransition = phase.next(sessionIndex: sessionIndex, sessionsPerCycle: sessionsPerCycle)
            let secondEnd = firstEnd.addingTimeInterval(phaseDuration)
            let second = ScheduledSpikePhase(
                phase: secondTransition.phase,
                sessionIndex: secondTransition.sessionIndex,
                phaseStart: firstEnd,
                phaseEnd: secondEnd
            )
            cards.append(ScheduledSpikeCardPlan(first: first, second: second))

            let afterSecond = second.phase.next(
                sessionIndex: second.sessionIndex,
                sessionsPerCycle: sessionsPerCycle
            )
            phase = afterSecond.phase
            sessionIndex = afterSecond.sessionIndex
            phaseStart = secondEnd
            duration = phaseDuration
        }
        return cards
    }
}

@MainActor
enum ScheduledLiveActivitySpikeRouter {
    private static let silentSoundName = "PassataSilent.caf"
    private static let alert = AlertConfiguration(
        title: "Passata phase",
        body: "A scheduled phase has started.",
        sound: .named(silentSoundName)
    )

    static func clearAll() async {
        let activities = Activity<PassataActivityAttributes>.activities
        ScheduledLiveActivitySpikeLog.record("clear requested: \(activities.count) existing cards")
        for activity in activities {
            await activity.end(nil, dismissalPolicy: .immediate)
            ScheduledLiveActivitySpikeLog.record("ended card \(activity.id)")
        }
    }

    static func startChain() async {
        await clearAll()
        let cards = ScheduledSpikeChainPlan.makeCards(startAt: .now)
        let count = await book(cards)
        ScheduledLiveActivitySpikeLog.record("start chain finished: \(count)/4 cards booked; each card carries two 1-minute phases")
    }

    static func bookUntilRefused() async {
        await clearAll()
        let cards = ScheduledSpikeChainPlan.makeCards(startAt: .now, cardCount: 24)
        let count = await book(cards)
        ScheduledLiveActivitySpikeLog.record("book until refused finished: \(count) cards accepted")
    }

    static func pause() async {
        let active = newestActiveActivity()
        guard let active,
              case .running(_, let endDate) = active.content.state.displayed(isStale: false).render else {
            ScheduledLiveActivitySpikeLog.record("Pause intent: no running active card")
            return
        }

        let state = active.content.state.displayed(isStale: false)
        let remaining = max(0, endDate.timeIntervalSinceNow)
        let paused = PassataActivityAttributes.ContentState(
            phase: state.phase,
            sessionIndex: state.sessionIndex,
            sessionsPerCycle: state.sessionsPerCycle,
            render: .paused(remainingSeconds: Int(ceil(remaining)), phaseDurationSeconds: Int(ScheduledSpikeChainPlan.phaseDuration))
        )
        await active.update(ActivityContent(state: paused, staleDate: nil, relevanceScore: active.content.relevanceScore))
        ScheduledLiveActivitySpikeLog.record("Pause intent: \(state.phase.displayName) paused with \(Int(ceil(remaining))) seconds remaining")
        await endPendingActivities(except: active.id)
    }

    static func resume() async {
        guard let active = newestActiveActivity() else {
            ScheduledLiveActivitySpikeLog.record("Resume intent: no active card")
            return
        }
        let state = active.content.state.displayed(isStale: false)
        guard case .paused(let seconds, _) = state.render else {
            ScheduledLiveActivitySpikeLog.record("Resume intent: active card is not paused")
            return
        }
        await clearAll()
        let cards = ScheduledSpikeChainPlan.makeCards(
            startAt: .now,
            startingWith: state.phase,
            sessionIndex: state.sessionIndex,
            firstPhaseDuration: TimeInterval(max(1, seconds))
        )
        let count = await book(cards)
        ScheduledLiveActivitySpikeLog.record("Resume intent: continued \(state.phase.displayName), booked \(count) replacement cards")
    }

    static func skip() async {
        guard let active = newestActiveActivity() else {
            ScheduledLiveActivitySpikeLog.record("Skip intent: no active card")
            return
        }
        let current = active.content.state.displayed(isStale: false)
        let next = current.phase.next(
            sessionIndex: current.sessionIndex,
            sessionsPerCycle: current.sessionsPerCycle
        )
        await clearAll()
        let cards = ScheduledSpikeChainPlan.makeCards(
            startAt: .now,
            startingWith: next.phase,
            sessionIndex: next.sessionIndex
        )
        let count = await book(cards)
        ScheduledLiveActivitySpikeLog.record("Skip intent: started \(next.phase.displayName), booked \(count) replacement cards")
    }

    private static func book(_ cards: [ScheduledSpikeCardPlan]) async -> Int {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            ScheduledLiveActivitySpikeLog.record("booking refused: Live Activities are disabled")
            return 0
        }

        var bookedCount = 0
        for (offset, card) in cards.enumerated() {
            let state = PassataActivityAttributes.ContentState(
                phase: card.first.phase,
                sessionIndex: card.first.sessionIndex,
                sessionsPerCycle: ScheduledSpikeChainPlan.sessionsPerCycle,
                render: .running(phaseStart: card.first.phaseStart, phaseEnd: card.first.phaseEnd),
                spikeFollowUp: card.second
            )
            let content = ActivityContent(
                state: state,
                staleDate: card.first.phaseEnd,
                relevanceScore: card.first.phaseStart.timeIntervalSince1970
            )
            do {
                let activity = try Activity<PassataActivityAttributes>.request(
                    attributes: PassataActivityAttributes(),
                    content: content,
                    pushType: nil,
                    style: .standard,
                    alertConfiguration: alert,
                    start: card.first.phaseStart
                )
                bookedCount += 1
                ScheduledLiveActivitySpikeLog.record(
                    "booked card \(bookedCount): \(card.first.phase.displayName) → \(card.second.phase.displayName), start \(card.first.phaseStart.ISO8601Format()), state \(activity.activityState)"
                )
            } catch {
                ScheduledLiveActivitySpikeLog.record("booking refused at card \(offset + 1): \(error.localizedDescription)")
                break
            }
        }
        return bookedCount
    }

    private static func newestActiveActivity() -> Activity<PassataActivityAttributes>? {
        Activity<PassataActivityAttributes>.activities
            .filter { $0.activityState == .active }
            .max { $0.content.relevanceScore < $1.content.relevanceScore }
    }

    private static func endPendingActivities(except identifier: String) async {
        for activity in Activity<PassataActivityAttributes>.activities
        where activity.id != identifier && activity.activityState == .pending {
            await activity.end(nil, dismissalPolicy: .immediate)
            ScheduledLiveActivitySpikeLog.record("cancelled pending card \(activity.id)")
        }
    }
}

nonisolated struct SpikePauseIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Pause chain"
    static let isDiscoverable = false
    static let openAppWhenRun = false

    func perform() async throws -> some IntentResult {
        await ScheduledLiveActivitySpikeRouter.pause()
        return .result()
    }
}

nonisolated struct SpikeResumeIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Resume chain"
    static let isDiscoverable = false
    static let openAppWhenRun = false

    func perform() async throws -> some IntentResult {
        await ScheduledLiveActivitySpikeRouter.resume()
        return .result()
    }
}

nonisolated struct SpikeSkipIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Skip phase"
    static let isDiscoverable = false
    static let openAppWhenRun = false

    func perform() async throws -> some IntentResult {
        await ScheduledLiveActivitySpikeRouter.skip()
        return .result()
    }
}
#endif
