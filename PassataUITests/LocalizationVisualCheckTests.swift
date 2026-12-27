import XCTest

@MainActor
final class LocalizationVisualCheckTests: XCTestCase {
    func testGermanSettingsAtLargestAccessibilitySize() {
        let app = XCUIApplication()
        app.launchArguments += [
            "-AppleLanguages", "(de)",
            "-AppleLocale", "de_DE",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
        ]
        app.launch()

        let settingsButton = app.buttons["Einstellungen"]
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 5))
        settingsButton.tap()
        XCTAssertTrue(app.staticTexts["Einstellungen"].waitForExistence(timeout: 5))
        attachScreenshot(of: app, named: "German settings root at largest text")

        let sessionPage = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Sitzung")).firstMatch
        XCTAssertTrue(sessionPage.waitForExistence(timeout: 5))
        sessionPage.tap()
        XCTAssertTrue(app.staticTexts["Fokus"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Kurze Pause"].exists)
        attachScreenshot(of: app, named: "German session settings at largest text")
    }

    private func attachScreenshot(of app: XCUIApplication, named name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
