//
//  PassataUITests.swift
//  PassataUITests
//
//  Created by João Vitor Leão Lustosa de Souza on 08/09/26.
//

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
    func testLaunchPerformance() throws {
        measure(metrics: [XCTApplicationLaunchMetric()]) {
            let app = XCUIApplication()
            app.launch()
            app.terminate()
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
        let controlsScreenshot = XCTAttachment(screenshot: app.screenshot())
        controlsScreenshot.name = "Localized duration stepper controls"
        controlsScreenshot.lifetime = .keepAlways
        add(controlsScreenshot)
        increaseFocusButton.tap()

        let prompt = app.alerts["Duration change"]
        XCTAssertTrue(prompt.waitForExistence(timeout: 5))
        XCTAssertTrue(prompt.buttons["Restart Session"].exists)
        XCTAssertTrue(prompt.buttons["Apply Next Session"].exists)
        XCTAssertTrue(prompt.buttons["Cancel"].exists)

        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Duration change prompt from Session page"
        screenshot.lifetime = .keepAlways
        add(screenshot)

        prompt.buttons["Cancel"].tap()
        let durationValue = app.buttons.matching(NSPredicate(format: "label MATCHES %@", "^[0-9]+ min$")).firstMatch
        XCTAssertTrue(durationValue.waitForExistence(timeout: 5))
        durationValue.tap()
        let entryPrompt = app.alerts["Set Focus"]
        XCTAssertTrue(entryPrompt.waitForExistence(timeout: 5))
        let entryScreenshot = XCTAttachment(screenshot: app.screenshot())
        entryScreenshot.name = "Localized custom duration prompt"
        entryScreenshot.lifetime = .keepAlways
        add(entryScreenshot)
    }

    @MainActor
    func testLookSettingsShowsMotionWithoutColourThemePicker() {
        let app = XCUIApplication()
        app.launch()
        app.buttons["Settings"].tap()

        let lookLink = app.buttons.containing(.staticText, identifier: "Look").firstMatch
        XCTAssertTrue(lookLink.waitForExistence(timeout: 5))
        lookLink.tap()

        XCTAssertFalse(app.staticTexts["Colour theme"].exists)
        XCTAssertTrue(app.staticTexts["Background motion"].exists)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Look settings labels"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }


    @MainActor
    func testCyclePreviewShowsHoursAndMinutes() {
        let app = XCUIApplication()
        app.launch()
        app.buttons["Settings"].tap()

        let cycleDuration = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", "2", "10")).firstMatch
        XCTAssertTrue(cycleDuration.waitForExistence(timeout: 5))
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Cycle duration in hours and minutes"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }
}
