#if DEBUG
import Foundation

/// Harness dos testes de UI (XCUITest). Só existe em builds DEBUG e só liga com `-uiTest` nos
/// argumentos de lançamento: troca a rede por um backend em memória e o RevenueCat por um
/// `PurchaseManager` roteirizado, para o paywall ser testado de ponta a ponta sem App Store.
///
/// Argumentos (pares `-chave valor`):
/// - `-uiTestAccount trial|expired|admin|founder|paywallOff|subscribed`
/// - `-uiTestPurchase success|cancel|fail`        (default success)
/// - `-uiTestRestore active|none|fail`            (default none)
/// - `-uiTestPlans ok|fail`                       (default ok)
/// - `-uiTestBackend online|offline`              (default online)
/// - `-uiTestCachedEntitlement entitled|blocked`  (cache local de uma sessão anterior)
/// - `-uiTestCachedPlan yes`                      (semana planejada no cache, para o paywall exibir)
/// - `-uiTestLockAfter <segundos>`                (trial expira no meio da sessão)
/// - `-uiTestWebhook delayed`                    (compra ativa no RevenueCat, backend ainda sem webhook)
/// - `-uiTestLockSignal 403`                      (o entitlement só revela o bloqueio depois de um
///                                                 403 — prova que o app reage ao 403 sozinho)
/// - `-uiTestBiometrics ok|cancel`                (Face ID roteirizado; ausente = aparelho sem biometria)
enum UITestHarness {
    struct Config: Sendable {
        enum Account: String, Sendable { case trial, expired, admin, founder, paywallOff, subscribed }
        enum Purchase: String, Sendable { case success, cancel, fail }
        enum Restore: String, Sendable { case active, none, fail }

        var account: Account = .trial
        var purchase: Purchase = .success
        var restore: Restore = .none
        var plansFail = false
        var offline = false
        var cachedEntitlement: String?
        var cachedPlan = false
        var lockAfter: TimeInterval?
        var lockSignalOnly403 = false
        var webhookDelayed = false
        var biometrics: String?
    }

    static let userId = "ui-test-user"

    static let config: Config? = {
        let args = ProcessInfo.processInfo.arguments
        guard args.contains("-uiTest") else { return nil }
        func value(_ key: String) -> String? {
            guard let index = args.firstIndex(of: key), index + 1 < args.count else { return nil }
            return args[index + 1]
        }
        var config = Config()
        if let raw = value("-uiTestAccount"), let account = Config.Account(rawValue: raw) { config.account = account }
        if let raw = value("-uiTestPurchase"), let purchase = Config.Purchase(rawValue: raw) { config.purchase = purchase }
        if let raw = value("-uiTestRestore"), let restore = Config.Restore(rawValue: raw) { config.restore = restore }
        config.plansFail = value("-uiTestPlans") == "fail"
        config.offline = value("-uiTestBackend") == "offline"
        config.cachedEntitlement = value("-uiTestCachedEntitlement")
        config.cachedPlan = value("-uiTestCachedPlan") == "yes"
        config.lockAfter = value("-uiTestLockAfter").flatMap(TimeInterval.init)
        config.lockSignalOnly403 = value("-uiTestLockSignal") == "403"
        config.biometrics = value("-uiTestBiometrics")
        config.webhookDelayed = value("-uiTestWebhook") == "delayed"
        return config
    }()

    static var isActive: Bool { config != nil }

    static let backend: UITestBackend? = config.map { UITestBackend(config: $0) }

    /// Estado isolado por execução: nada do simulador vaza para o teste nem do teste para o app real.
    nonisolated(unsafe) static let defaults: UserDefaults = {
        let suite = "com.athly.runner.uitest"
        UserDefaults().removePersistentDomain(forName: suite)
        return UserDefaults(suiteName: suite)!
    }()

    /// Chamado no `App.init`, antes de qualquer `@StateObject`.
    static func prepare() {
        guard let config else { return }
        TrainingPlanCache.shared.clear()
        HealthKitRunsCache.shared.clear()
        if config.cachedPlan { TrainingPlanCache.shared.save(sampleSnapshot()) }
        if let cached = config.cachedEntitlement {
            let entitled = cached == "entitled"
            EntitlementCache(defaults: defaults).save(
                EntitlementResponse(paywallEnabled: true, entitled: entitled, isAdmin: false,
                                    isFounderEligible: false, trialEndsAt: nil,
                                    trialDaysRemaining: entitled ? 5 : nil),
                userId: userId
            )
        }
    }

    static var sessionTokens: SessionTokens? {
        guard isActive else { return nil }
        let payload = Data(#"{"sub":"\#(userId)","email":"runner@athly.test"}"#.utf8)
            .base64EncodedString()
            .replacingOccurrences(of: "=", with: "")
        return SessionTokens(accessToken: "e30.\(payload).sig", refreshToken: "ui-test-refresh")
    }

    static func makeAPIClient() -> APIClient? {
        guard let backend else { return nil }
        return APIClient(
            transport: { try await backend.handle($0) },
            persistTokens: { _ in },
            deleteTokens: {},
            recordValidationFailure: { _ in }
        )
    }

    static let biometricVault: (any BiometricSessionVault)? = config.map { ScriptedBiometricVault(outcome: $0.biometrics) }

    @MainActor
    static func makeEntitlementManager() -> EntitlementManager? {
        guard let backend, let config else { return nil }
        return EntitlementManager(
            purchaseManager: ScriptedPurchaseManager(config: config, backend: backend),
            cache: EntitlementCache(defaults: defaults)
        )
    }

    /// Semana planejada a partir de amanhã, no formato do backend.
    private static func sampleSnapshot() -> TrainingPlanCacheSnapshot {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        let workouts: [(Int, String, String)] = [
            (1, "Rodagem leve", "6 km em ritmo confortável"),
            (3, "Tiros curtos", "6 × 400 m com 90 s de trote"),
            (5, "Regenerativo", "4 km bem leve"),
            (6, "Longão", "14 km progressivo"),
        ]
        let json = workouts.map { offset, title, description in
            let date = formatter.string(from: Calendar.current.date(byAdding: .day, value: offset, to: Date())!)
            return #"{"id":"w\#(offset)","date":"\#(date)","sportType":"running","title":"\#(title)","description":"\#(description)","blocks":[],"status":"scheduled"}"#
        }.joined(separator: ",")
        let data = Data(#"{"weeklyGoals":[],"allWorkouts":[\#(json)],"updatedAt":"2026-01-01T00:00:00Z"}"#.utf8)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try! decoder.decode(TrainingPlanCacheSnapshot.self, from: data)
    }
}

/// Backend em memória com as mesmas regras do `SubscriptionGuard`.
actor UITestBackend {
    private let config: UITestHarness.Config
    private let launchedAt = Date()
    private var subscribed: Bool
    private var served403 = false
    /// Entitlement no RevenueCat (lado do device), independente do webhook no backend.
    private var revenueCatActive: Bool

    init(config: UITestHarness.Config) {
        self.config = config
        self.subscribed = config.account == .subscribed
        self.revenueCatActive = config.account == .subscribed
    }

    /// Compra/restauração concluída: o RevenueCat ativa na hora; o webhook chega ao backend
    /// junto, a não ser que o cenário o atrase.
    func markPurchased() {
        revenueCatActive = true
        if !config.webhookDelayed { subscribed = true }
    }
    func isRevenueCatActive() -> Bool { revenueCatActive }

    private var lockedMidSession: Bool {
        guard let lockAfter = config.lockAfter else { return false }
        return Date().timeIntervalSince(launchedAt) >= lockAfter
    }

    private var paywallEnabled: Bool { config.account != .paywallOff }
    private var isAdmin: Bool { config.account == .admin }

    /// O que o `SubscriptionGuard` decide nas rotas pagas.
    private var entitled: Bool { entitled(trialOver: lockedMidSession) }

    /// O que `/billing/entitlement` reporta. Com `lockSignalOnly403`, só depois de um 403 servido.
    private var reportedEntitled: Bool {
        entitled(trialOver: lockedMidSession && (!config.lockSignalOnly403 || served403))
    }

    private func entitled(trialOver: Bool) -> Bool {
        !paywallEnabled || isAdmin || (config.account == .trial && !trialOver) || subscribed
    }

    /// O backend real responde `entitled: true` com o kill switch desligado. O dublê responde
    /// `false` (e um trial) de propósito: o teste só passa se o app obedecer `paywallEnabled`.
    private var entitlementBody: String {
        if !paywallEnabled {
            return #"{"paywallEnabled":false,"entitled":false,"isAdmin":false,"isFounderEligible":false,"trialEndsAt":null,"trialDaysRemaining":5}"#
        }
        let inTrial = config.account == .trial && reportedEntitled
        let trialDays = inTrial && !subscribed ? "5" : "null"
        return #"{"paywallEnabled":true,"entitled":\#(reportedEntitled),"isAdmin":\#(isAdmin),"isFounderEligible":\#(config.account == .founder),"trialEndsAt":null,"trialDaysRemaining":\#(trialDays)}"#
    }

    func handle(_ request: URLRequest) async throws -> (Data, URLResponse) {
        let path = request.url?.path ?? ""
        if config.offline { throw URLError(.notConnectedToInternet) }
        if path == "/users/me", request.httpMethod == "DELETE" {
            return respond(request, 200, #"{"deleted":true}"#)
        }

        switch path {
        case "/users/me":
            return respond(request, 200, #"{"id":"\#(UITestHarness.userId)","email":"runner@athly.test","name":"Corredor Teste","weight":70,"height":175,"assessmentCompleted":true,"legalConsentRequired":false}"#)
        case "/billing/entitlement":
            return respond(request, 200, entitlementBody)
        default:
            break
        }

        let paid = ["/training-plans", "/weekly-goals", "/workouts", "/goals", "/ai-planner"]
        if paid.contains(where: path.hasPrefix), !entitled {
            served403 = true
            return respond(request, 403, #"{"statusCode":403,"error":"Forbidden","code":"BILLING_SUBSCRIPTION_REQUIRED","message":"Assinatura necessária."}"#)
        }
        return respond(request, 404, #"{"statusCode":404,"error":"Not Found","message":"ui-test"}"#)
    }

    private func respond(_ request: URLRequest, _ status: Int, _ body: String) -> (Data, URLResponse) {
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil,
                                       headerFields: ["Content-Type": "application/json"])!
        return (Data(body.utf8), response)
    }
}

/// Cofre biométrico em memória: nunca toca o Keychain nem mostra o Face ID do sistema.
final class ScriptedBiometricVault: BiometricSessionVault, @unchecked Sendable {
    private let outcome: String?
    private let lock = NSLock()
    private var tokens: SessionTokens?

    init(outcome: String?) { self.outcome = outcome }

    var kind: BiometryKind { outcome == nil ? .none : .faceID }
    func hasSession() -> Bool { lock.withLock { tokens != nil } }
    func authenticate(reason: String) async throws {
        if outcome != "ok" { throw BiometricLoginError.cancelled }
    }
    func store(_ tokens: SessionTokens) throws { lock.withLock { self.tokens = tokens } }
    func retrieve(reason: String) async throws -> SessionTokens? {
        try await authenticate(reason: reason)
        return lock.withLock { tokens }
    }
    func clear() { lock.withLock { tokens = nil } }
}

/// `PurchaseManager` roteirizado pelos argumentos de lançamento.
struct ScriptedPurchaseManager: PurchaseManager {
    let config: UITestHarness.Config
    let backend: UITestBackend

    func hasActiveEntitlement() async -> Bool { await backend.isRevenueCatActive() }

    func loadPlans(founder: Bool) async throws -> [PaywallPlan] {
        try await Task.sleep(nanoseconds: 300_000_000)
        if config.plansFail { throw PurchaseError.notConfigured }
        return founder
            ? [PaywallPlan(id: "founder_annual", period: .annual, priceText: "R$ 149,90", monthlyEquivalentText: "R$ 12,49", savingsPercent: 50, fallbackTitle: "Founder anual"),
               PaywallPlan(id: "founder_monthly", period: .monthly, priceText: "R$ 24,90", monthlyEquivalentText: nil, savingsPercent: nil, fallbackTitle: "Founder mensal")]
            : [PaywallPlan(id: "basic_annual", period: .annual, priceText: "R$ 199,90", monthlyEquivalentText: "R$ 16,66", savingsPercent: 44, fallbackTitle: "Basic anual"),
               PaywallPlan(id: "basic_monthly", period: .monthly, priceText: "R$ 29,90", monthlyEquivalentText: nil, savingsPercent: nil, fallbackTitle: "Basic mensal")]
    }

    func purchase(planId: String, founder: Bool) async throws -> PurchaseOutcome {
        try await Task.sleep(nanoseconds: 300_000_000)
        switch config.purchase {
        case .success:
            await backend.markPurchased()
            return .purchased
        case .cancel:
            return .cancelled
        case .fail:
            throw URLError(.cannotConnectToHost)
        }
    }

    func restorePurchases() async throws -> Bool {
        try await Task.sleep(nanoseconds: 300_000_000)
        switch config.restore {
        case .active:
            await backend.markPurchased()
            return true
        case .none:
            return false
        case .fail:
            throw URLError(.cannotConnectToHost)
        }
    }

    func identify(appUserId: String) async {}
    func syncSubscriberAttributes(email: String?, isFounderEligible: Bool) async {}
    func signOut() async {}
    func entitlementUpdates() -> AsyncStream<Bool> { AsyncStream { $0.finish() } }
}
#endif
