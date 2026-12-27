#if canImport(ActivityKit) && !os(macOS) && !os(visionOS)
import ActivityKit
import Foundation
import XCTest
@testable import Passata

final class PassataActivityDisplayStateTests: XCTestCase {
    func testFollowUpDisplaysNextPhaseWhenStaleOrPastItsBoundary() {
        let phaseEnd = Date(timeIntervalSinceReferenceDate: 1_120)
        let nextPhaseEnd = phaseEnd.addingTimeInterval(60)
        let state = PassataActivityAttributes.ContentState(
            phase: .focus,
            sessionIndex: 1,
            sessionsPerCycle: 4,
            render: .running(phaseStart: phaseEnd.addingTimeInterval(-120), phaseEnd: phaseEnd),
            followUp: .phase(
                phase: .shortBreak,
                sessionIndex: 1,
                phaseStart: phaseEnd,
                phaseEnd: nextPhaseEnd
            )
        )

        let beforeBoundary = state.displayed(at: phaseEnd.addingTimeInterval(-1), isStale: false)
        let afterBoundary = state.displayed(at: phaseEnd, isStale: false)
        let staleBeforeBoundary = state.displayed(at: phaseEnd.addingTimeInterval(-1), isStale: true)

        XCTAssertEqual(beforeBoundary.phase, .focus)
        XCTAssertEqual(afterBoundary.phase, .shortBreak)
        XCTAssertEqual(afterBoundary.sessionIndex, 1)
        XCTAssertEqual(afterBoundary.render, .running(phaseStart: phaseEnd, phaseEnd: nextPhaseEnd))
        XCTAssertEqual(staleBeforeBoundary, afterBoundary)
    }

    func testWaitingAndCycleCompleteFollowUpsRenderAsCompleteWithoutControls() {
        let phaseEnd = Date(timeIntervalSinceReferenceDate: 1_120)
        for followUp in [PassataActivityFollowUp.waiting, .complete] {
            let state = PassataActivityAttributes.ContentState(
                phase: .longBreak,
                sessionIndex: 4,
                sessionsPerCycle: 4,
                render: .running(phaseStart: phaseEnd.addingTimeInterval(-180), phaseEnd: phaseEnd),
                followUp: followUp
            )

            let displayed = state.displayed(at: phaseEnd, isStale: false)

            XCTAssertEqual(displayed.phase, .longBreak)
            XCTAssertEqual(displayed.sessionIndex, 4)
            XCTAssertEqual(displayed.render, .complete)
        }
    }

    func testContentStateWithoutFollowUpDecodesForExistingActivities() throws {
        let original = PassataActivityAttributes.ContentState(
            phase: .focus,
            sessionIndex: 2,
            sessionsPerCycle: 4,
            render: .running(
                phaseStart: Date(timeIntervalSinceReferenceDate: 1_000),
                phaseEnd: Date(timeIntervalSinceReferenceDate: 1_120)
            )
        )
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(original)) as? [String: Any])
        object.removeValue(forKey: "followUp")
        let data = try JSONSerialization.data(withJSONObject: object)

        let decoded = try JSONDecoder().decode(PassataActivityAttributes.ContentState.self, from: data)

        XCTAssertNil(decoded.followUp)
        XCTAssertEqual(decoded.phase, .focus)
        XCTAssertEqual(decoded.sessionIndex, 2)
        XCTAssertEqual(decoded.render, original.render)
    }
}
#endif
