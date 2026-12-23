import XCTest

/// E2E do login com Face ID: ativar nos Ajustes → sair → voltar sem senha. O cofre biométrico é um
/// dublê em memória (`-uiTestBiometrics`, ver `UITestHarness`); o prompt real só existe no aparelho.
final class BiometricLoginUITests: XCTestCase {
    private let timeout: TimeInterval = 10

    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func launch(biometrics: String?) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTest", "-AppleLanguages", "(pt-BR)", "-AppleLocale", "pt_BR"]
            + (biometrics.map { ["-uiTestBiometrics", $0] } ?? [])
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["tab.dashboard"].firstMatch.waitForExistence(timeout: timeout))
        let splash = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Athly Runner")).firstMatch
        XCTAssertTrue(splash.waitForNonExistence(timeout: timeout))
        return app
    }

    @MainActor
    private func openSettings(_ app: XCUIApplication) {
        let tab = app.descendants(matching: .any)["tab.profile"].firstMatch
        let gear = app.buttons["Ajustes"].firstMatch
        // O primeiro toque logo após o splash às vezes se perde.
        for _ in 0..<3 where !gear.exists {
            tab.tap()
            _ = gear.waitForExistence(timeout: 2)
        }
        gear.tap()
        XCTAssertTrue(app.navigationBars["Ajustes"].waitForExistence(timeout: timeout))
    }

    @MainActor
    private func biometricToggle(_ app: XCUIApplication) -> XCUIElement {
        app.switches["settings.biometricLogin"].firstMatch
    }

    @MainActor
    private func tapToggle(_ app: XCUIApplication) {
        let toggle = biometricToggle(app)
        for _ in 0..<5 where !toggle.isHittable { app.swipeUp() }
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)).tap()
    }

    @MainActor
    private func logoutAndOpenLogin(_ app: XCUIApplication) {
        let logout = app.buttons["Sair da conta"].firstMatch
        for _ in 0..<5 where !logout.isHittable { app.swipeUp() }
        logout.tap()
        let confirm = app.sheets.buttons["Sair da conta"].firstMatch
        if confirm.waitForExistence(timeout: 3) {
            confirm.tap()
        } else {
            app.buttons.matching(identifier: "Sair da conta").allElementsBoundByIndex.last?.tap()
        }
        let existing = app.buttons["Já tenho uma conta"].firstMatch
        XCTAssertTrue(existing.waitForExistence(timeout: timeout), "welcome not shown after logout")
        existing.tap()
        XCTAssertTrue(app.buttons["Entrar"].firstMatch.waitForExistence(timeout: timeout))
    }

    @MainActor
    func testEnableLogoutAndLogBackIn() {
        let app = launch(biometrics: "ok")
        openSettings(app)
        tapToggle(app)
        let on = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == '1'"), object: biometricToggle(app))
        XCTAssertEqual(XCTWaiter.wait(for: [on], timeout: timeout), .completed)

        logoutAndOpenLogin(app)
        let button = app.buttons["login.biometric"].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: timeout))
        button.tap()
        XCTAssertTrue(app.descendants(matching: .any)["tab.dashboard"].firstMatch.waitForExistence(timeout: timeout))
    }

    @MainActor
    func testCancelledConfirmationKeepsItOffAndLoginAsksForPassword() {
        let app = launch(biometrics: "cancel")
        openSettings(app)
        tapToggle(app)
        XCTAssertEqual(biometricToggle(app).value as? String, "0")
        logoutAndOpenLogin(app)
        XCTAssertFalse(app.buttons["login.biometric"].exists)
    }

    @MainActor
    func testDeviceWithoutBiometricsHidesTheOption() {
        let app = launch(biometrics: nil)
        openSettings(app)
        XCTAssertFalse(biometricToggle(app).exists)
        logoutAndOpenLogin(app)
        XCTAssertFalse(app.buttons["login.biometric"].exists)
    }
}
