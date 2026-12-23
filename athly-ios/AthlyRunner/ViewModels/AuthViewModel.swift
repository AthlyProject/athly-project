import Foundation
import SwiftUI
import UIKit
import AuthenticationServices
import GoogleSignIn

@MainActor
final class AuthViewModel: ObservableObject {
    @Published var isAuthenticated = false
    @Published var isLoading = false
    @Published var errorMessage: String?
    @Published var userName: String = ""
    @Published private(set) var hasFinishedInitialSessionRestore = false
    /// Gate do questionário de onboarding (mesmo fluxo do athly-frontend).
    /// nil = ainda não sabemos (perfil não carregado) → não bloqueia; false = precisa responder.
    @Published private(set) var assessmentCompleted: Bool? = nil
    /// Gate de completar perfil: contas criadas via login social não têm data de nascimento/peso/altura.
    /// `true` → mostra a etapa de completar perfil antes do questionário.
    @Published private(set) var needsProfileCompletion = false
    /// Gate de aceite legal: conta sem aceite registrado (anterior a este controle) ou aceite de
    /// uma versão antiga dos Termos/Privacidade. Bloqueia o app até o novo aceite.
    @Published private(set) var needsLegalConsent = false
    /// Login social pausado porque criaria uma conta nova sem aceite de Termos/Privacidade: a UI
    /// mostra o aceite e chama `confirmPendingSocialSignIn()` (reenvia o mesmo token).
    @Published var pendingSocialSignIn: PendingSocialSignIn?

    /// A conta atual ativou "Entrar com Face ID" nos Ajustes.
    @Published private(set) var biometricLoginEnabled = false
    /// Há uma sessão guardada que o Face ID pode reabrir na tela de login.
    @Published private(set) var canLoginWithBiometrics = false
    let biometryKind: BiometryKind
    private let biometricVault: any BiometricSessionVault
    private let biometricPreference: BiometricLoginPreference

    init() {
        #if DEBUG
        biometricVault = UITestHarness.biometricVault ?? KeychainBiometricSessionVault()
        biometricPreference = BiometricLoginPreference(defaults: UITestHarness.isActive ? UITestHarness.defaults : .standard)
        #else
        biometricVault = KeychainBiometricSessionVault()
        biometricPreference = BiometricLoginPreference(defaults: .standard)
        #endif
        biometryKind = biometricVault.kind
        canLoginWithBiometrics = biometryKind != .none && biometricVault.hasSession()
        observeSessionExpiry()
        loadSavedTokens()
    }

    /// Sessão rejeitada pelo backend (401 irrecuperável, emitido pelo `APIClient`): desloga e
    /// deixa o `RootView` redirecionar para a tela de login. Guard idempotente — vários requests
    /// podem disparar 401 ao mesmo tempo, mas só o primeiro (já autenticado) efetiva o logout.
    private func observeSessionExpiry() {
        NotificationCenter.default.addObserver(
            forName: .athlySessionExpired,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let version = notification.userInfo?["sessionVersion"] as? UUID else { return }
            Task { @MainActor [weak self] in
                guard let self else { return }
                if await self.clearLocalSession(expectedVersion: version) {
                    self.errorMessage = String(localized: "Sua sessão expirou. Faça login novamente.")
                }
            }
        }
    }

    func login(email: String, password: String) async {
        isLoading = true
        errorMessage = nil

        do {
            _ = try await APIClient.shared.login(email: email, password: password)
            discardBiometricSession()
            isAuthenticated = true
            postAuthChanged(true)
            await refreshUserName()
        } catch {
            errorMessage = error.localizedDescription
        }

        isLoading = false
    }

    /// Solicita o código de redefinição de senha. Sempre "sucede" do ponto de vista do usuário
    /// (o backend responde com a mesma mensagem genérica, exista ou não a conta) — só falha em
    /// caso de erro de rede/servidor.
    func requestPasswordReset(email: String) async -> Bool {
        isLoading = true
        errorMessage = nil

        do {
            _ = try await APIClient.shared.forgotPassword(email: email)
            isLoading = false
            return true
        } catch {
            errorMessage = error.localizedDescription
            isLoading = false
            return false
        }
    }

    /// Confirma o código digitado antes de avançar para a tela de nova senha — passo
    /// intermediário do fluxo de "esqueci minha senha".
    func verifyResetCode(email: String, code: String) async -> Bool {
        isLoading = true
        errorMessage = nil

        do {
            _ = try await APIClient.shared.verifyResetCode(email: email, code: code)
            isLoading = false
            return true
        } catch {
            errorMessage = error.localizedDescription
            isLoading = false
            return false
        }
    }

    /// Revalida o código e define a nova senha. Em caso de sucesso o backend revoga todas as
    /// sessões — o usuário precisa logar novamente com a nova senha.
    func resetPassword(email: String, code: String, newPassword: String) async -> Bool {
        isLoading = true
        errorMessage = nil

        do {
            _ = try await APIClient.shared.resetPassword(email: email, code: code, newPassword: newPassword)
            discardBiometricSession()
            isLoading = false
            return true
        } catch {
            errorMessage = error.localizedDescription
            isLoading = false
            return false
        }
    }

    /// `name` (opcional) só pré-preenche a etapa "Seus dados" — o backend recebe o nome lá.
    func register(email: String, password: String, name: String? = nil) async {
        isLoading = true
        errorMessage = nil

        do {
            _ = try await APIClient.shared.register(email: email, password: password)
            discardBiometricSession()
            if let name, !name.isEmpty { userName = name }
            assessmentCompleted = false
            needsProfileCompletion = true
            // O cadastro por email já envia (e o backend registra) o aceite.
            needsLegalConsent = false
            isAuthenticated = true
            postAuthChanged(true)
        } catch {
            errorMessage = error.localizedDescription
        }

        isLoading = false
    }

    // MARK: - Login social

    /// Fluxo do Google: abre a folha do GoogleSignIn, troca o id_token no backend e entra.
    /// `legalConsent`: o usuário já aceitou Termos + Privacidade nesta tela.
    func signInWithGoogle(legalConsent: Bool = false) async {
        errorMessage = nil
        guard let presenting = Self.topViewController() else {
            errorMessage = String(localized: "Não foi possível abrir o login do Google.")
            return
        }

        isLoading = true
        do {
            let result = try await GIDSignIn.sharedInstance.signIn(withPresenting: presenting)
            guard let idToken = result.user.idToken?.tokenString else {
                throw AuthError.missingProviderToken
            }
            try await exchangeSocialToken(.google(idToken: idToken), legalConsent: legalConsent)
        } catch let error as GIDSignInError where error.code == .canceled {
            // Usuário cancelou — não é erro.
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    /// Fluxo da Apple: recebe a credential do `SignInWithAppleButton`, troca o identity token no
    /// backend e entra. O nome só vem na primeira autorização; repassamos quando disponível.
    func signInWithApple(credential: ASAuthorizationAppleIDCredential, legalConsent: Bool = false) async {
        errorMessage = nil
        isLoading = true
        do {
            guard let tokenData = credential.identityToken,
                  let identityToken = String(data: tokenData, encoding: .utf8) else {
                throw AuthError.missingProviderToken
            }
            let fullName = [credential.fullName?.givenName, credential.fullName?.familyName]
                .compactMap { $0 }
                .joined(separator: " ")
            try await exchangeSocialToken(
                .apple(identityToken: identityToken, fullName: fullName.isEmpty ? nil : fullName),
                legalConsent: legalConsent
            )
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    /// Reenvia o login social pausado, agora com o aceite de Termos + Privacidade.
    func confirmPendingSocialSignIn() async {
        guard let pending = pendingSocialSignIn else { return }
        pendingSocialSignIn = nil
        errorMessage = nil
        isLoading = true
        do {
            try await exchangeSocialToken(pending, legalConsent: true)
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    func cancelPendingSocialSignIn() {
        pendingSocialSignIn = nil
    }

    /// Troca o token do provedor por uma sessão. Se o backend recusar por falta de aceite (conta
    /// nova), guarda o token em `pendingSocialSignIn` para a UI pedir o aceite.
    private func exchangeSocialToken(_ request: PendingSocialSignIn, legalConsent: Bool) async throws {
        do {
            switch request {
            case .google(let idToken):
                _ = try await APIClient.shared.loginWithGoogle(idToken: idToken, legalConsent: legalConsent)
            case .apple(let identityToken, let fullName):
                _ = try await APIClient.shared.loginWithApple(
                    identityToken: identityToken,
                    fullName: fullName,
                    legalConsent: legalConsent
                )
            }
            await completeSocialSignIn()
        } catch APIError.legalConsentRequired where !legalConsent {
            pendingSocialSignIn = request
        }
    }

    /// Registra o aceite das versões vigentes (tela de aceite bloqueante do `RootView`).
    func acceptLegalConsent() async {
        errorMessage = nil
        do {
            let profile = try await APIClient.shared.acceptLegalConsent()
            applyProfile(profile)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Passo comum aos dois provedores: entra e carrega o perfil (que define os gates
    /// de completar perfil e de questionário).
    private func completeSocialSignIn() async {
        discardBiometricSession()
        isAuthenticated = true
        postAuthChanged(true)
        await refreshUserName()
    }

    /// Ponto único que mapeia um `UserProfile` recém-carregado no estado publicado:
    /// nome exibido + gates de onboarding. Toda tela que recebe um perfil atualizado
    /// (login, restauração de sessão, PUT /users/profile) deve passar por aqui.
    func applyProfile(_ profile: UserProfile) {
        userName = profile.name ?? ""
        // Gate do questionário: perfis antigos sem o campo contam como completos (fail-open).
        assessmentCompleted = profile.assessmentCompleted ?? true
        // Gate de completar perfil: contas sociais nascem sem peso/altura.
        needsProfileCompletion = profile.weight == nil || profile.height == nil
        // Gate de aceite legal: backend antigo sem o campo não bloqueia (fail-open).
        needsLegalConsent = profile.legalConsentRequired ?? false
    }

    /// Atualiza apenas o nome exibido. Para telas de *edição* de perfil, que não devem
    /// reabrir os gates de onboarding caso o usuário limpe peso/altura.
    func updateDisplayName(_ name: String?) {
        userName = name ?? ""
    }

    /// Apresenta o GoogleSignIn e devolve o idToken — usado para *vincular* a conta Google sem
    /// trocar a sessão atual. Retorna `nil` se o usuário cancelar.
    func acquireGoogleIdToken() async throws -> String? {
        guard let presenting = Self.topViewController() else {
            throw AuthError.missingProviderToken
        }
        do {
            let result = try await GIDSignIn.sharedInstance.signIn(withPresenting: presenting)
            guard let idToken = result.user.idToken?.tokenString else {
                throw AuthError.missingProviderToken
            }
            return idToken
        } catch let error as GIDSignInError where error.code == .canceled {
            return nil
        }
    }

    /// Com o login biométrico ativo, a sessão vai para o cofre protegido em vez de ser descartada.
    func logout() async {
        if biometricPreference.isEnabled(for: await APIClient.shared.currentUserId()),
           let tokens = await APIClient.shared.endSession() {
            // Falha ao guardar não impede o logout: o próximo login só pede a senha.
            canLoginWithBiometrics = (try? biometricVault.store(tokens)) != nil
        }
        await clearLocalSession()
    }

    // MARK: - Login com Face ID

    func refreshBiometricLoginState() async {
        biometricLoginEnabled = biometricPreference.isEnabled(for: await APIClient.shared.currentUserId())
    }

    /// Liga/desliga o login biométrico da conta atual. Ligar exige confirmar a biometria.
    /// Devolve a mensagem de erro a exibir, se houver.
    func setBiometricLogin(_ enabled: Bool) async -> String? {
        guard enabled else {
            biometricPreference.disable()
            discardBiometricSession()
            biometricLoginEnabled = false
            return nil
        }
        do {
            try await biometricVault.authenticate(
                reason: String(localized: "Confirme para ativar o login com \(biometryKind.displayName).")
            )
            guard let userId = await APIClient.shared.currentUserId() else { return nil }
            biometricPreference.enable(for: userId)
            biometricLoginEnabled = true
            return nil
        } catch BiometricLoginError.cancelled {
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    func loginWithBiometrics() async {
        guard !isLoading else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            guard let tokens = try await biometricVault.retrieve(
                reason: String(localized: "Entre na sua conta Athly.")
            ) else {
                discardBiometricSession()
                errorMessage = String(localized: "Sua sessão expirou. Faça login novamente.")
                return
            }
            try await APIClient.shared.resumeSession(tokens)
            // A sessão ativa passa a renovar os tokens; a cópia do cofre ficaria obsoleta.
            discardBiometricSession()
            if let userId = await APIClient.shared.currentUserId() { biometricPreference.enable(for: userId) }
            await openInstalledSession()
        } catch BiometricLoginError.cancelled {
            // Usuário cancelou — não é erro.
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func discardBiometricSession() {
        biometricVault.clear()
        canLoginWithBiometrics = false
    }

    func refreshUserName() async {
        guard let profile = try? await APIClient.shared.getUserProfile() else { return }
        applyProfile(profile)
    }

    /// Chamado pela AssessmentView após o POST /assessment com sucesso.
    func markAssessmentCompleted() {
        assessmentCompleted = true
    }

    /// Exclui a conta no servidor (cascade de todos os dados) e limpa a sessão local.
    func deleteAccount() async -> Bool {
        do {
            try await APIClient.shared.deleteAccount()
            biometricPreference.disable()
            discardBiometricSession()
            await clearLocalSession()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    @discardableResult
    private func clearLocalSession(expectedVersion: UUID? = nil) async -> Bool {
        guard await APIClient.shared.clearTokens(ifVersion: expectedVersion) else { return false }
        TrainingPlanCache.shared.clear()
        HealthKitRunsCache.shared.clear()
        AchievementStore.shared.clear()
        DetectedRunAckStore.shared.clear()
        isAuthenticated = false
        biometricLoginEnabled = false
        assessmentCompleted = nil
        needsProfileCompletion = false
        needsLegalConsent = false
        pendingSocialSignIn = nil
        postAuthChanged(false)
        return true
    }

    private func loadSavedTokens() {
        let restoreInterval = PerformanceTrace.signposter.beginInterval("SessionRestore")
        let tokens: SessionTokens
        do {
            #if DEBUG
            let stored = try UITestHarness.sessionTokens ?? SessionTokenStore.load()
            #else
            let stored = try SessionTokenStore.load()
            #endif
            guard let saved = stored else {
                hasFinishedInitialSessionRestore = true
                PerformanceTrace.signposter.endInterval("SessionRestore", restoreInterval)
                return
            }
            tokens = saved
        } catch {
            // Não apaga credenciais se o Keychain estiver indisponível.
            errorMessage = error.localizedDescription
            hasFinishedInitialSessionRestore = true
            PerformanceTrace.signposter.endInterval("SessionRestore", restoreInterval)
            return
        }
        Task {
            defer { PerformanceTrace.signposter.endInterval("SessionRestore", restoreInterval) }
            await APIClient.shared.setTokens(access: tokens.accessToken, refresh: tokens.refreshToken)
            await openInstalledSession()
            hasFinishedInitialSessionRestore = true
        }
    }

    /// Valida a sessão já instalada no `APIClient` (restaurada ou reaberta com Face ID) e entra.
    private func openInstalledSession() async {
        do {
            let profile = try await APIClient.shared.getUserProfile()
            isAuthenticated = true
            postAuthChanged(true)
            applyProfile(profile)
        } catch APIError.unauthorized {
            // A notificação de expiração limpa apenas a versão rejeitada da sessão.
        } catch is CancellationError {
            // Logout/troca de conta durante a restauração.
        } catch {
            // Network error: assume still authenticated (offline mode).
            isAuthenticated = true
            postAuthChanged(true)
        }
    }

    /// Avisa o `EntitlementManager` (via NotificationCenter) para ligar/desligar o app_user_id do
    /// RevenueCat. Mantém este ViewModel desacoplado do SDK de compras.
    private func postAuthChanged(_ authenticated: Bool) {
        NotificationCenter.default.post(
            name: .athlyAuthChanged, object: nil, userInfo: ["authenticated": authenticated]
        )
    }

    /// View controller ativo para apresentar a folha do GoogleSignIn.
    private static func topViewController() -> UIViewController? {
        let windowScene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        let window = windowScene?.windows.first { $0.isKeyWindow } ?? windowScene?.windows.first
        var top = window?.rootViewController
        while let presented = top?.presentedViewController {
            top = presented
        }
        return top
    }
}

/// Token de provedor social guardado enquanto o usuário aceita Termos + Privacidade.
enum PendingSocialSignIn: Identifiable {
    case google(idToken: String)
    case apple(identityToken: String, fullName: String?)

    var id: String {
        switch self {
        case .google(let idToken): return "google-\(idToken)"
        case .apple(let identityToken, _): return "apple-\(identityToken)"
        }
    }
}

enum AuthError: LocalizedError {
    case missingProviderToken

    var errorDescription: String? {
        switch self {
        case .missingProviderToken:
            return String(localized: "Não foi possível obter as credenciais do provedor. Tente novamente.")
        }
    }
}
