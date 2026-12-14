import Foundation
import SwiftUI
import UIKit

/// Último entitlement que o backend confirmou, por usuário. Usado quando o backend não responde
/// (offline, timeout): o app não tranca admin/trial/assinante por falta de rede. O backend
/// continua sendo quem bloqueia de verdade (`SubscriptionGuard`).
struct EntitlementCache: @unchecked Sendable {
    let defaults: UserDefaults

    private func key(_ userId: String) -> String { "athly.entitlement.\(userId)" }

    func load(userId: String) -> EntitlementResponse? {
        guard let data = defaults.data(forKey: key(userId)) else { return nil }
        return try? JSONDecoder().decode(EntitlementResponse.self, from: data)
    }

    func save(_ value: EntitlementResponse, userId: String) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        defaults.set(data, forKey: key(userId))
    }

}

/// Fonte única de verdade do acesso pago no app.
///
/// - O backend decide (`GET /billing/entitlement`): kill switch `paywallEnabled`, bypass de admin
///   (`ADMIN_EMAILS`/role), trial de 14 dias e assinatura do webhook.
/// - O RevenueCat ativo também libera, cobrindo o atraso entre a compra e o webhook.
/// - Sem resposta do backend: usa o último valor salvo desse usuário; sem cache, libera (fail-open).
@MainActor
final class EntitlementManager: ObservableObject {
    /// Kill switch do servidor. Enquanto false, ninguém vê paywall.
    @Published private(set) var paywallEnabled = false
    @Published private(set) var isEntitled = true
    @Published private(set) var isAdmin = false
    @Published private(set) var isFounderEligible = false
    /// Dias restantes do trial backend (banner "X dias restantes"). Nil = sem banner.
    @Published private(set) var trialDaysRemaining: Int? = nil

    /// True quando o app deve ser trocado pelo paywall bloqueante (trial acabou, sem assinatura).
    var isBlocked: Bool { paywallEnabled && !isEntitled }

    private let purchaseManager: PurchaseManager
    private let cache: EntitlementCache
    private let fetchEntitlement: @Sendable () async throws -> EntitlementResponse
    private let currentUserId: @Sendable () async -> String?
    private var observers: [NSObjectProtocol] = []
    /// Refreshes concorrentes (login, foreground, 403, compra) podem terminar fora de ordem:
    /// só o mais recente aplica, para um snapshot velho não desfazer um bloqueio/compra novo.
    private var refreshGeneration = 0

    init(
        purchaseManager: PurchaseManager = RevenueCatPurchaseManager(),
        cache: EntitlementCache = EntitlementCache(defaults: .standard),
        fetchEntitlement: @escaping @Sendable () async throws -> EntitlementResponse = {
            try await APIClient.shared.getEntitlement()
        },
        currentUserId: @escaping @Sendable () async -> String? = {
            await APIClient.shared.currentUserId()
        }
    ) {
        self.purchaseManager = purchaseManager
        self.cache = cache
        self.fetchEntitlement = fetchEntitlement
        self.currentUserId = currentUserId
        // Roda após o App.init() (onde o RevenueCat é configurado): seguro acessar o SDK aqui.
        Task { [weak self] in
            await self?.refresh()
            await self?.observeEntitlementUpdates()
        }
        observeAppEvents()
    }

    /// Re-checa no login/logout, ao voltar para o app e quando qualquer chamada leva 403 de assinatura.
    private func observeAppEvents() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: .athlyAuthChanged, object: nil, queue: .main) { [weak self] note in
            let authenticated = (note.userInfo?["authenticated"] as? Bool) ?? false
            Task { @MainActor [weak self] in
                guard let self else { return }
                if authenticated, let userId = await self.currentUserId() {
                    await self.identify(userId)
                } else {
                    await self.signOut()
                }
            }
        })
        observers.append(center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in await self?.refresh() }
        })
        observers.append(center.addObserver(forName: .athlySubscriptionRequired, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in await self?.refresh() }
        })
    }

    func refresh() async {
        refreshGeneration += 1
        let generation = refreshGeneration
        guard let userId = await currentUserId() else {
            if generation == refreshGeneration { apply(nil, rcActive: false) }
            return
        }
        async let rcActive = purchaseManager.hasActiveEntitlement()
        let snapshot: EntitlementResponse?
        if let fresh = try? await fetchEntitlement() {
            cache.save(fresh, userId: userId)
            snapshot = fresh
        } else {
            snapshot = cache.load(userId: userId)
        }
        let active = await rcActive
        guard generation == refreshGeneration else { return }
        apply(snapshot, rcActive: active)
    }

    /// `nil` = sem informação nenhuma (deslogado, ou offline sem cache): libera.
    private func apply(_ snapshot: EntitlementResponse?, rcActive: Bool) {
        guard let snapshot else {
            paywallEnabled = false
            isEntitled = true
            isAdmin = false
            isFounderEligible = false
            trialDaysRemaining = nil
            return
        }
        // Backend anterior ao campo: `entitled` já reflete o kill switch, então tratar como ligado é seguro.
        paywallEnabled = snapshot.paywallEnabled ?? true
        isAdmin = snapshot.isAdmin
        isFounderEligible = snapshot.isFounderEligible ?? false
        trialDaysRemaining = paywallEnabled ? snapshot.trialDaysRemaining : nil
        isEntitled = !paywallEnabled || snapshot.entitled || snapshot.isAdmin || rcActive
    }

    /// Liga o RevenueCat ao id do usuário Athly (app_user_id = id Athly, para casar com o webhook).
    func identify(_ userId: String) async {
        // Aplica o último valor conhecido na hora: um usuário bloqueado não vê o app piscar
        // enquanto o backend responde.
        if let cached = cache.load(userId: userId) { apply(cached, rcActive: false) }
        await purchaseManager.identify(appUserId: userId)
        await refresh()
        let profile = try? await APIClient.shared.getUserProfile()
        await purchaseManager.syncSubscriberAttributes(
            email: profile?.email,
            isFounderEligible: isFounderEligible
        )
    }

    func signOut() async {
        await purchaseManager.signOut()
        apply(nil, rcActive: false)
    }

    // MARK: - Paywall

    func loadPlans() async throws -> [PaywallPlan] {
        try await purchaseManager.loadPlans(founder: isFounderEligible)
    }

    func purchase(_ plan: PaywallPlan) async throws -> PurchaseOutcome {
        let outcome = try await purchaseManager.purchase(planId: plan.id, founder: isFounderEligible)
        if outcome == .purchased {
            // O webhook pode chegar depois: o RevenueCat ativo já libera no `refresh`.
            await refresh()
        }
        return outcome
    }

    /// Retorna se havia assinatura para restaurar.
    func restore() async throws -> Bool {
        let restored = try await purchaseManager.restorePurchases()
        await refresh()
        return restored
    }

    /// Reage a renovação/expiração/compra fora do app. Em mudança do RevenueCat, se ativou libera
    /// na hora; se desativou, re-checa o backend (mantém o override de admin).
    private func observeEntitlementUpdates() async {
        for await active in purchaseManager.entitlementUpdates() {
            // Ativou: libera na hora; o refresh em seguida acerta banner de trial e afins.
            if active { isEntitled = true }
            await refresh()
        }
    }
}
