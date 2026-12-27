import XCTest

@MainActor
final class LocalizationVisualCheckTests: XCTestCase {
    func testBrazilianPortugueseScreens() {
        verifyLocalizedScreens(
            language: "pt-BR",
            locale: "pt_BR",
            labels: LocalizedScreenLabels(
                settings: "Ajustes",
                session: "Sessão",
                look: "Visual",
                sound: "Som",
                focus: "Durante o foco",
                focusOption: "Foco",
                shortBreak: "Pausa curta",
                motion: "Animação do fundo",
                haptics: "Resposta tátil",
                keepAwake: "Manter tela ativa"
            )
        )
    }

    func testJapaneseScreens() {
        verifyLocalizedScreens(
            language: "ja",
            locale: "ja_JP",
            labels: LocalizedScreenLabels(
                settings: "設定",
                session: "セッション",
                look: "外観",
                sound: "サウンド",
                focus: "集中中",
                focusOption: "集中",
                shortBreak: "短い休憩",
                motion: "背景の動き",
                haptics: "触覚フィードバック",
                keepAwake: "画面をオンのままにする"
            )
        )
    }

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

    private func verifyLocalizedScreens(language: String, locale: String, labels: LocalizedScreenLabels) {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(\(language))", "-AppleLocale", locale]
        app.launch()

        XCTAssertTrue(app.buttons[labels.settings].waitForExistence(timeout: 5))
        attachScreenshot(of: app, named: "\(language) timer")

        let settingsButton = app.buttons[labels.settings]
        settingsButton.tap()
        XCTAssertTrue(app.staticTexts[labels.settings].waitForExistence(timeout: 5))
        attachScreenshot(of: app, named: "\(language) settings root")

        openSettingsPage(labels.session, in: app)
        XCTAssertTrue(app.staticTexts[labels.focusOption].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts[labels.shortBreak].exists)
        attachScreenshot(of: app, named: "\(language) session settings")
        returnToSettingsRoot(in: app)

        openSettingsPage(labels.look, in: app)
        XCTAssertTrue(app.staticTexts[labels.motion].waitForExistence(timeout: 5))
        attachScreenshot(of: app, named: "\(language) look settings")
        returnToSettingsRoot(in: app)

        openSettingsPage(labels.sound, in: app)
        XCTAssertTrue(app.switches[labels.haptics].waitForExistence(timeout: 5))
        attachScreenshot(of: app, named: "\(language) sound settings")
        returnToSettingsRoot(in: app)

        openSettingsPage(labels.focus, in: app)
        XCTAssertTrue(app.switches[labels.keepAwake].waitForExistence(timeout: 5))
        attachScreenshot(of: app, named: "\(language) focus settings")
        app.terminate()
    }

    private func openSettingsPage(_ label: String, in app: XCUIApplication) {
        let page = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", label)).firstMatch
        XCTAssertTrue(page.waitForExistence(timeout: 5), "Missing settings page: \(label)")
        page.tap()
    }

    private func returnToSettingsRoot(in app: XCUIApplication) {
        let backButton = app.navigationBars.buttons.firstMatch
        XCTAssertTrue(backButton.waitForExistence(timeout: 5))
        backButton.tap()
    }
}

private struct LocalizedScreenLabels {
    let settings: String
    let session: String
    let look: String
    let sound: String
    let focus: String
    let focusOption: String
    let shortBreak: String
    let motion: String
    let haptics: String
    let keepAwake: String
}
