import Foundation
import RevenueCat

/// Identificadores do RevenueCat. O entitlement precisa bater EXATAMENTE com o identifier do
/// entitlement no dashboard do RevenueCat.
enum Entitlements {
    static let basic = "basic"
}

/// Plano exibido no paywall, já resolvido a partir da offering do RevenueCat. A UI nunca toca
/// em tipos do SDK — é o que permite testar o paywall com um `PurchaseManager` falso.
struct PaywallPlan: Identifiable, Equatable, Sendable {
    enum Period: Sendable { case annual, monthly, other }

    /// Identificador do pacote na offering (ex.: `$rc_annual`).
    let id: String
    let period: Period
    /// Valor cobrado, já localizado pela App Store (ex.: "R$ 199,90").
    let priceText: String
    /// Equivalente mensal de um plano anual (ex.: "R$ 16,66"). Nil para o mensal.
    let monthlyEquivalentText: String?
    /// Economia do anual frente a 12 mensalidades, em % inteiro arredondado para baixo.
    let savingsPercent: Int?
    /// Nome do produto na App Store, usado só para períodos que o paywall não conhece.
    let fallbackTitle: String
}

enum PurchaseOutcome: Equatable, Sendable {
    case purchased
    /// O usuário fechou a folha de pagamento da Apple: não é erro, não mostra mensagem.
    case cancelled
}

/// Abstração sobre o provedor de compras (RevenueCat). Mantém o resto do app desacoplado do SDK.
protocol PurchaseManager: Sendable {
    /// True se o entitlement basic está ativo no `CustomerInfo` atual.
    func hasActiveEntitlement() async -> Bool
    /// Planos da offering `founder` (lista de espera) ou `default`, anual primeiro.
    func loadPlans(founder: Bool) async throws -> [PaywallPlan]
    func purchase(planId: String, founder: Bool) async throws -> PurchaseOutcome
    /// Restaura compras da conta Apple. Retorna se o entitlement ficou ativo.
    func restorePurchases() async throws -> Bool
    /// Liga o `app_user_id` do RevenueCat ao id do usuário Athly (para o webhook casar no backend).
    func identify(appUserId: String) async
    /// Mantém atributos úteis no RevenueCat para targeting/diagnóstico das ofertas.
    func syncSubscriberAttributes(email: String?, isFounderEligible: Bool) async
    func signOut() async
    /// Stream que emite `isActive` do entitlement a cada mudança de `CustomerInfo` (renovação, expiração…).
    func entitlementUpdates() -> AsyncStream<Bool>
}

/// Implementação real sobre o SDK do RevenueCat (StoreKit 2).
struct RevenueCatPurchaseManager: PurchaseManager {
    func hasActiveEntitlement() async -> Bool {
        guard Purchases.isConfigured else { return false }
        let info = try? await Purchases.shared.customerInfo()
        return info?.entitlements[Entitlements.basic]?.isActive == true
    }

    func loadPlans(founder: Bool) async throws -> [PaywallPlan] {
        let packages = try await packages(founder: founder)
        let monthly = packages.first { $0.packageType == .monthly }
        return packages.map { package in
            let product = package.storeProduct
            switch package.packageType {
            case .annual:
                return PaywallPlan(
                    id: package.identifier,
                    period: .annual,
                    priceText: package.localizedPriceString,
                    monthlyEquivalentText: product.localizedPricePerMonth,
                    savingsPercent: monthly.flatMap { Self.savings(annual: product.price, monthly: $0.storeProduct.price) },
                    fallbackTitle: product.localizedTitle
                )
            case .monthly:
                return PaywallPlan(id: package.identifier, period: .monthly, priceText: package.localizedPriceString,
                                   monthlyEquivalentText: nil, savingsPercent: nil, fallbackTitle: product.localizedTitle)
            default:
                return PaywallPlan(id: package.identifier, period: .other, priceText: package.localizedPriceString,
                                   monthlyEquivalentText: nil, savingsPercent: nil, fallbackTitle: product.localizedTitle)
            }
        }
    }

    func purchase(planId: String, founder: Bool) async throws -> PurchaseOutcome {
        guard let package = try await packages(founder: founder).first(where: { $0.identifier == planId }) else {
            throw PurchaseError.notConfigured
        }
        let result = try await Purchases.shared.purchase(package: package)
        return result.userCancelled ? .cancelled : .purchased
    }

    func restorePurchases() async throws -> Bool {
        guard Purchases.isConfigured else { throw PurchaseError.notConfigured }
        let info = try await Purchases.shared.restorePurchases()
        return info.entitlements[Entitlements.basic]?.isActive == true
    }

    /// Offering `founder` para a lista de espera, senão a `default`/atual. Anual, mensal, resto.
    private func packages(founder: Bool) async throws -> [Package] {
        guard Purchases.isConfigured else { throw PurchaseError.notConfigured }
        let offerings = try await Purchases.shared.offerings()
        guard let offering = offerings.offering(identifier: founder ? "founder" : "default") ?? offerings.current else {
            throw PurchaseError.notConfigured
        }
        let preferred = [offering.annual, offering.monthly].compactMap { $0 }
        let ids = Set(preferred.map(\.identifier))
        return preferred + offering.availablePackages.filter { !ids.contains($0.identifier) }
    }

    static func savings(annual: Decimal, monthly: Decimal) -> Int? {
        let yearOfMonthly = monthly * 12
        guard yearOfMonthly > 0, annual < yearOfMonthly else { return nil }
        let ratio = NSDecimalNumber(decimal: (yearOfMonthly - annual) / yearOfMonthly).doubleValue
        let percent = Int((ratio * 100).rounded(.down))
        return percent > 0 ? percent : nil
    }

    func identify(appUserId: String) async {
        guard Purchases.isConfigured else { return }
        _ = try? await Purchases.shared.logIn(appUserId)
    }

    func syncSubscriberAttributes(email: String?, isFounderEligible: Bool) async {
        guard Purchases.isConfigured else { return }
        Purchases.shared.attribution.setEmail(email)
        Purchases.shared.attribution.setAttributes([
            "founder": isFounderEligible ? "true" : "false",
        ])
    }

    func signOut() async {
        guard Purchases.isConfigured else { return }
        _ = try? await Purchases.shared.logOut()
    }

    func entitlementUpdates() -> AsyncStream<Bool> {
        AsyncStream { continuation in
            guard Purchases.isConfigured else { continuation.finish(); return }
            let task = Task {
                for await info in Purchases.shared.customerInfoStream {
                    continuation.yield(info.entitlements[Entitlements.basic]?.isActive == true)
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

/// Stub para previews/simulador (sem SDK ativo). Não realiza compras.
struct StubPurchaseManager: PurchaseManager {
    func hasActiveEntitlement() async -> Bool { false }
    func loadPlans(founder: Bool) async throws -> [PaywallPlan] { throw PurchaseError.notConfigured }
    func purchase(planId: String, founder: Bool) async throws -> PurchaseOutcome { throw PurchaseError.notConfigured }
    func restorePurchases() async throws -> Bool { throw PurchaseError.notConfigured }
    func identify(appUserId: String) async {}
    func syncSubscriberAttributes(email: String?, isFounderEligible: Bool) async {}
    func signOut() async {}
    func entitlementUpdates() -> AsyncStream<Bool> { AsyncStream { $0.finish() } }
}

enum PurchaseError: LocalizedError {
    case notConfigured

    var errorDescription: String? {
        String(localized: "Assinaturas ainda não estão disponíveis nesta versão.")
    }
}
