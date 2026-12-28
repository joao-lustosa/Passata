import XCTest

final class PassataUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false

        // On macOS, Passata stays running in the background (menu bar presence, see
        // AppDelegate.applicationShouldTerminateAfterLastWindowClosed) instead of quitting when
        // its window closes. Without this, a leftover instance from a previous test/run sits in
        // "Running Background" and XCUIApplication's next launch() fails to activate it.
        MainActor.assumeIsolated {
            XCUIApplication().terminate()
        }
    }

    override func tearDownWithError() throws {
        MainActor.assumeIsolated {
            XCUIApplication().terminate()
        }
    }

    @MainActor
    func testDurationChangePromptAppearsFromSessionPage() {
        let app = XCUIApplication()
        app.launch()

        let startFocusButton = app.buttons["Start Focus"]
        let startButton = app.buttons["Start"]
        let resumeButton = app.buttons["Resume"]
        let pauseButton = app.buttons["Pause"]
        let startNextButton = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Start ")).firstMatch
        if startNextButton.waitForExistence(timeout: 2) {
            let startsBreak = startNextButton.label.localizedCaseInsensitiveContains("break")
            startNextButton.tap()
            if startsBreak {
                let skipButton = app.buttons["Skip"]
                XCTAssertTrue(skipButton.waitForExistence(timeout: 5))
                skipButton.tap()
            }
        } else if startFocusButton.exists {
            startFocusButton.tap()
        } else if startButton.exists {
            startButton.tap()
        } else if resumeButton.exists {
            resumeButton.tap()
        } else {
            XCTAssertTrue(pauseButton.waitForExistence(timeout: 5))
        }

        app.buttons["Settings"].tap()
        let sessionLink = app.buttons.containing(.staticText, identifier: "Session").firstMatch
        XCTAssertTrue(sessionLink.waitForExistence(timeout: 5))
        sessionLink.tap()

        let increaseFocusButton = app.buttons["Increase Focus"]
        XCTAssertTrue(app.buttons["Decrease Focus"].waitForExistence(timeout: 5))
        XCTAssertTrue(increaseFocusButton.waitForExistence(timeout: 5))
        attachScreenshot(of: app, named: "Localized duration stepper controls")
        increaseFocusButton.tap()

        let prompt = app.alerts["Duration change"]
        XCTAssertTrue(prompt.waitForExistence(timeout: 5))
        XCTAssertTrue(prompt.buttons["Restart Session"].exists)
        XCTAssertTrue(prompt.buttons["Apply Next Session"].exists)
        XCTAssertTrue(prompt.buttons["Cancel"].exists)

        attachScreenshot(of: app, named: "Duration change prompt from Session page")

        prompt.buttons["Cancel"].tap()
        let durationValue = app.buttons.matching(NSPredicate(format: "label MATCHES %@", "^[0-9]+ min$")).firstMatch
        XCTAssertTrue(durationValue.waitForExistence(timeout: 5))
        durationValue.tap()
        let entryPrompt = app.alerts["Set Focus"]
        XCTAssertTrue(entryPrompt.waitForExistence(timeout: 5))
        attachScreenshot(of: app, named: "Localized custom duration prompt")
    }

    @MainActor
    func testCyclePreviewShowsHoursAndMinutes() {
        let app = XCUIApplication()
        app.launch()
        app.buttons["Settings"].tap()

        let cycleDuration = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@", "2 hr, 10 min")).firstMatch
        XCTAssertTrue(cycleDuration.waitForExistence(timeout: 5))
        attachScreenshot(of: app, named: "Cycle duration in hours and minutes")
    }
}
