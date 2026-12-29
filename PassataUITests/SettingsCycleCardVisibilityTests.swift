import XCTest

final class SettingsCycleCardVisibilityTests: XCTestCase {
    @MainActor
    func testYourCycleCardAppearsOnlyOnSettingsRootAndSessionPage() {
        let app = XCUIApplication()
        app.launch()

        let cycleCard = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", "Your cycle"))
        app.buttons["Settings"].tap()
        XCTAssertTrue(cycleCard.firstMatch.waitForExistence(timeout: 5))

        let sessionLink = app.buttons.containing(.staticText, identifier: "Session").firstMatch
        XCTAssertTrue(sessionLink.waitForExistence(timeout: 5))
        sessionLink.tap()
        XCTAssertTrue(app.navigationBars["Session"].waitForExistence(timeout: 5))
        XCTAssertTrue(cycleCard.firstMatch.waitForExistence(timeout: 5))

        for page in ["Look", "Sound", "While you focus"] {
            app.navigationBars.buttons.firstMatch.tap()
            let link = app.buttons.containing(.staticText, identifier: page).firstMatch
            XCTAssertTrue(link.waitForExistence(timeout: 5))
            link.tap()
            XCTAssertTrue(app.navigationBars[page].waitForExistence(timeout: 5))
            XCTAssertFalse(cycleCard.firstMatch.exists, "The Your Cycle card should be absent from \(page).")
        }
    }
}
