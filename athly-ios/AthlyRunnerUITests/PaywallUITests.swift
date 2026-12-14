import XCTest

/// E2E do paywall. Cada teste lança o app com `-uiTest` e um cenário: o backend e o RevenueCat são
/// dublês em memória (ver `UITestHarness`), então o fluxo inteiro — sessão, entitlement, gate no
/// `RootView`, compra, restauração — roda de verdade, só sem rede e sem App Store.
final class PaywallUITests: XCTestCase {
    private let timeout: TimeInterval = 10

    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func launch(_ args: [String: String]) -> XCUIApplication {
        let app = XCUIApplication()
        // pt-BR fixo: as asserções de texto e de preço (R$) não dependem do idioma do simulador.
        app.launchArguments = ["-uiTest", "-AppleLanguages", "(pt-BR)", "-AppleLocale", "pt_BR"]
            + args.flatMap { ["-\($0.key)", $0.value] }
        app.launch()
        // O splash de abertura fica por cima (sem receber toques) até a sessão restaurar.
        let splash = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Athly Runner")).firstMatch
        XCTAssertTrue(splash.waitForNonExistence(timeout: timeout), "launch splash never dismissed")
        return app
    }

    @MainActor
    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    @MainActor
    private func assertMainApp(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element(app, "tab.dashboard").waitForExistence(timeout: timeout), "main app not shown", file: file, line: line)
        XCTAssertFalse(element(app, "paywall.blocking").exists, "paywall should not block", file: file, line: line)
    }

    @MainActor
    private func assertBlocked(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element(app, "paywall.blocking").waitForExistence(timeout: timeout), "blocking paywall not shown", file: file, line: line)
        XCTAssertFalse(element(app, "tab.dashboard").exists, "main app leaked behind paywall", file: file, line: line)
    }

    /// O primeiro toque logo após o fade do splash às vezes se perde: repete até a aba ficar selecionada.
    @MainActor
    private func selectTab(_ app: XCUIApplication, _ id: String, file: StaticString = #filePath, line: UInt = #line) {
        let tab = element(app, id)
        for _ in 0..<3 where !tab.isSelected {
            tab.tap()
            _ = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "selected == true"), object: tab)], timeout: 2)
        }
        XCTAssertTrue(tab.isSelected, "\(id) not selected", file: file, line: line)
    }

    @MainActor
    private func waitForPlans(_ app: XCUIApplication) {
        XCTAssertTrue(element(app, "paywall.plan.annual").waitForExistence(timeout: timeout), "plans not loaded")
    }

    // MARK: - Who sees the paywall

    @MainActor
    func testExpiredUserIsBlockedByPaywall() {
        let app = launch(["uiTestAccount": "expired"])
        assertBlocked(app)
        XCTAssertFalse(element(app, "paywall.close").exists, "blocking paywall must not be dismissible")
    }

    @MainActor
    func testAdminNeverSeesPaywall() {
        let app = launch(["uiTestAccount": "admin"])
        assertMainApp(app)
        XCTAssertFalse(element(app, "trialBanner").exists)
    }

    @MainActor
    func testTrialUserUsesAppAndSeesCountdown() {
        let app = launch(["uiTestAccount": "trial"])
        assertMainApp(app)
        selectTab(app, "tab.plan")
        XCTAssertTrue(element(app, "trialBanner").waitForExistence(timeout: timeout))
        XCTAssertTrue(app.staticTexts["Período de teste: 5 dias restantes"].exists)
    }

    @MainActor
    func testSubscriberIsNotBlocked() {
        let app = launch(["uiTestAccount": "subscribed"])
        assertMainApp(app)
    }

    /// O dublê responde `entitled:false` + trial com o switch desligado: só passa se o app
    /// obedecer `paywallEnabled` (sem paywall e sem banner de trial).
    @MainActor
    func testServerKillSwitchHidesPaywallAndTrialBanner() {
        let app = launch(["uiTestAccount": "paywallOff"])
        assertMainApp(app)
        selectTab(app, "tab.plan")
        XCTAssertFalse(element(app, "trialBanner").waitForExistence(timeout: 3))
        XCTAssertFalse(element(app, "paywall.blocking").exists)
    }

    // MARK: - Content

    @MainActor
    func testBlockingPaywallShowsLockedWeekAndPreselectsYearly() {
        let app = launch(["uiTestAccount": "expired", "uiTestCachedPlan": "yes"])
        assertBlocked(app)
        XCTAssertTrue(app.staticTexts["Sua próxima semana já está pronta"].waitForExistence(timeout: timeout))
        XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "paywall.preview.workout").count, 4)
        XCTAssertTrue(app.staticTexts["Longão"].exists)

        waitForPlans(app)
        XCTAssertTrue(element(app, "paywall.plan.annual").isSelected, "yearly must be preselected")
        XCTAssertFalse(element(app, "paywall.plan.monthly").isSelected)
        XCTAssertTrue(app.staticTexts["R$ 199,90"].exists, "billed yearly amount shown")
        XCTAssertTrue(app.staticTexts["≈ R$ 16,66/mês"].exists, "monthly equivalent shown")
        XCTAssertTrue(app.staticTexts["Economia de 44%"].exists, "savings badge shown (VoiceOver label)")
        XCTAssertTrue(element(app, "paywall.cta").label.contains("Desbloquear plano"))

        element(app, "paywall.plan.monthly").tap()
        XCTAssertTrue(element(app, "paywall.plan.monthly").isSelected)
        XCTAssertFalse(element(app, "paywall.plan.annual").isSelected)
    }

    @MainActor
    func testWithoutCachedPlanShowsCapabilities() {
        let app = launch(["uiTestAccount": "expired"])
        assertBlocked(app)
        XCTAssertTrue(element(app, "paywall.capabilities").waitForExistence(timeout: timeout))
        XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "paywall.preview.workout").count, 0)
        waitForPlans(app)
        XCTAssertTrue(element(app, "paywall.cta").label.contains("Assinar"))
    }

    @MainActor
    func testFounderSeesFounderPricing() {
        let app = launch(["uiTestAccount": "founder"])
        assertBlocked(app)
        waitForPlans(app)
        XCTAssertTrue(element(app, "paywall.founder").exists)
        XCTAssertTrue(app.staticTexts["R$ 149,90"].exists)
        XCTAssertFalse(app.staticTexts["R$ 199,90"].exists)
    }

    @MainActor
    func testBlockingPaywallKeepsLegalAndAccountExits() {
        let app = launch(["uiTestAccount": "expired"])
        assertBlocked(app)
        waitForPlans(app)
        for id in ["paywall.restore", "paywall.terms", "paywall.privacy", "paywall.signOut", "paywall.deleteAccount"] {
            XCTAssertTrue(element(app, id).isHittable, "\(id) must be tappable while blocked")
        }
    }

    // MARK: - Purchase

    @MainActor
    func testPurchaseUnlocksApp() {
        let app = launch(["uiTestAccount": "expired", "uiTestPurchase": "success"])
        assertBlocked(app)
        waitForPlans(app)
        element(app, "paywall.cta").tap()
        assertMainApp(app)
    }

    /// RevenueCat ativo libera antes do webhook chegar ao backend.
    @MainActor
    func testPurchaseUnlocksBeforeWebhookArrives() {
        let app = launch(["uiTestAccount": "expired", "uiTestPurchase": "success", "uiTestWebhook": "delayed"])
        assertBlocked(app)
        waitForPlans(app)
        element(app, "paywall.cta").tap()
        assertMainApp(app)
    }

    @MainActor
    func testCancelledPurchaseStaysOnPaywallWithoutError() {
        let app = launch(["uiTestAccount": "expired", "uiTestPurchase": "cancel"])
        assertBlocked(app)
        waitForPlans(app)
        element(app, "paywall.cta").tap()
        // The scripted purchase settles in ~0.3 s; the CTA then leaves "Confirmando…".
        sleep(1)
        XCTAssertTrue(element(app, "paywall.cta").waitForEnabled(timeout: timeout))
        XCTAssertFalse(element(app, "paywall.cta").label.contains("Confirmando"))
        XCTAssertFalse(element(app, "paywall.error").exists)
        assertBlocked(app)
    }

    @MainActor
    func testFailedPurchaseShowsErrorAndStaysBlocked() {
        let app = launch(["uiTestAccount": "expired", "uiTestPurchase": "fail"])
        assertBlocked(app)
        waitForPlans(app)
        element(app, "paywall.cta").tap()
        XCTAssertTrue(element(app, "paywall.error").waitForExistence(timeout: timeout))
        assertBlocked(app)
    }

    // MARK: - Restore

    @MainActor
    func testRestoreUnlocksApp() {
        let app = launch(["uiTestAccount": "expired", "uiTestRestore": "active"])
        assertBlocked(app)
        element(app, "paywall.restore").tap()
        assertMainApp(app)
    }

    @MainActor
    func testRestoreWithNothingToRestoreExplains() {
        let app = launch(["uiTestAccount": "expired", "uiTestRestore": "none"])
        assertBlocked(app)
        element(app, "paywall.restore").tap()
        XCTAssertTrue(element(app, "paywall.message").waitForExistence(timeout: timeout))
        XCTAssertTrue(app.staticTexts["Nenhuma assinatura encontrada para esta conta Apple."].exists)
        assertBlocked(app)
    }

    // MARK: - Store unavailable

    @MainActor
    func testPlansUnavailableOffersRetry() {
        let app = launch(["uiTestAccount": "expired", "uiTestPlans": "fail"])
        assertBlocked(app)
        XCTAssertTrue(element(app, "paywall.unavailable").waitForExistence(timeout: timeout))
        XCTAssertTrue(element(app, "paywall.retry").exists)
        XCTAssertFalse(element(app, "paywall.cta").exists)
        // Restore and the account exits still work while the store is down.
        XCTAssertTrue(element(app, "paywall.restore").exists)
        XCTAssertTrue(element(app, "paywall.signOut").exists)
    }

    // MARK: - Account exits

    @MainActor
    func testSignOutFromPaywall() {
        let app = launch(["uiTestAccount": "expired"])
        assertBlocked(app)
        element(app, "paywall.signOut").tap()
        XCTAssertTrue(element(app, "authWelcome").waitForExistence(timeout: timeout))
        XCTAssertFalse(element(app, "paywall.blocking").exists)
    }

    @MainActor
    func testDeleteAccountFromPaywallAsksThenSignsOut() {
        let app = launch(["uiTestAccount": "expired"])
        assertBlocked(app)
        element(app, "paywall.deleteAccount").tap()
        let confirm = app.buttons["Excluir conta e dados"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: timeout), "delete must ask for confirmation")
        confirm.tap()
        XCTAssertTrue(element(app, "authWelcome").waitForExistence(timeout: timeout))
    }

    // MARK: - Mid-session and offline

    /// O entitlement só "descobre" o fim do trial por causa do 403: prova o caminho 403 → re-check.
    @MainActor
    func testTrialEndingMidSessionLocksOnSubscriptionRequired403() {
        let app = launch(["uiTestAccount": "trial", "uiTestLockAfter": "10", "uiTestLockSignal": "403"])
        assertMainApp(app)
        sleep(10)
        // Voltar ao app dispara chamadas pagas (geração automática da semana) → 403.
        XCUIDevice.shared.press(.home)
        app.activate()
        assertBlocked(app)
    }

    @MainActor
    func testTrialEndingWhileAwayLocksOnReturn() {
        let app = launch(["uiTestAccount": "trial", "uiTestLockAfter": "3"])
        assertMainApp(app)
        XCUIDevice.shared.press(.home)
        sleep(4)
        app.activate()
        assertBlocked(app)
    }

    @MainActor
    func testOfflineWithCachedEntitlementKeepsAccess() {
        let app = launch(["uiTestAccount": "expired", "uiTestBackend": "offline", "uiTestCachedEntitlement": "entitled"])
        assertMainApp(app)
    }

    @MainActor
    func testOfflineWithCachedBlockKeepsPaywall() {
        let app = launch(["uiTestAccount": "trial", "uiTestBackend": "offline", "uiTestCachedEntitlement": "blocked"])
        assertBlocked(app)
    }

    @MainActor
    func testOfflineWithoutCacheFailsOpen() {
        let app = launch(["uiTestAccount": "expired", "uiTestBackend": "offline"])
        assertMainApp(app)
    }

    // MARK: - Voluntary paywall

    @MainActor
    func testTrialBannerOpensDismissiblePaywall() {
        let app = launch(["uiTestAccount": "trial"])
        assertMainApp(app)
        selectTab(app, "tab.plan")
        let subscribe = element(app, "trialBanner.subscribe")
        XCTAssertTrue(subscribe.waitForExistence(timeout: timeout))
        subscribe.tap()
        XCTAssertTrue(element(app, "paywall.dismissible").waitForExistence(timeout: timeout))
        XCTAssertFalse(element(app, "paywall.signOut").exists, "account exits only on the blocking paywall")
        element(app, "paywall.close").tap()
        XCTAssertTrue(element(app, "paywall.dismissible").waitForNonExistence(timeout: timeout))
        XCTAssertTrue(element(app, "tab.plan").exists)
    }

    @MainActor
    func testPurchaseFromDismissiblePaywallClosesIt() {
        let app = launch(["uiTestAccount": "trial", "uiTestPurchase": "success"])
        assertMainApp(app)
        selectTab(app, "tab.plan")
        let subscribe = element(app, "trialBanner.subscribe")
        XCTAssertTrue(subscribe.waitForExistence(timeout: timeout))
        subscribe.tap()
        waitForPlans(app)
        element(app, "paywall.cta").tap()
        XCTAssertTrue(element(app, "paywall.dismissible").waitForNonExistence(timeout: timeout))
        XCTAssertFalse(element(app, "trialBanner").waitForExistence(timeout: 2), "subscriber no longer sees trial countdown")
    }
}

private extension XCUIElement {

    func waitForEnabled(timeout: TimeInterval) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: self)
        return XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed
    }
}
