import Foundation
import LocalAuthentication
import Security

enum BiometryKind: Sendable {
    case none, faceID, touchID

    var displayName: String { self == .touchID ? "Touch ID" : "Face ID" }
    var systemImage: String { self == .touchID ? "touchid" : "faceid" }
}

enum BiometricLoginError: LocalizedError {
    /// O usuário (ou o sistema) fechou o Face ID — não é erro para exibir.
    case cancelled
    case unavailable(BiometryKind)
    case failed(BiometryKind)

    var errorDescription: String? {
        switch self {
        case .cancelled:
            return nil
        case .unavailable(let kind):
            return String(localized: "\(kind.displayName) não está disponível. Verifique os Ajustes do iPhone e tente novamente.")
        case .failed(let kind):
            return String(localized: "Não foi possível confirmar com \(kind.displayName). Tente novamente.")
        }
    }
}

/// Guarda a sessão de quem saiu da conta para que o próximo login peça só a biometria.
/// Só tem conteúdo entre o logout e o próximo login; a sessão ativa fica no `SessionTokenStore`.
protocol BiometricSessionVault: Sendable {
    /// Biometria do aparelho, mesmo que ainda não configurada ou sem permissão.
    var kind: BiometryKind { get }
    /// Verifica se há sessão guardada sem pedir a biometria.
    func hasSession() -> Bool
    func authenticate(reason: String) async throws
    func store(_ tokens: SessionTokens) throws
    /// Pede a biometria e devolve a sessão; `nil` se ela não existe mais (ex.: rosto recadastrado).
    func retrieve(reason: String) async throws -> SessionTokens?
    func clear()
}

struct KeychainBiometricSessionVault: BiometricSessionVault {
    private static var query: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "app.athly.runner.biometric",
            kSecAttrAccount as String: "athly_biometric_session",
        ]
    }

    var kind: BiometryKind {
        let context = LAContext()
        // `biometryType` só é preenchido depois de `canEvaluatePolicy`.
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        switch context.biometryType {
        case .faceID: return .faceID
        case .touchID: return .touchID
        default: return .none
        }
    }

    func hasSession() -> Bool {
        let context = LAContext()
        context.interactionNotAllowed = true
        var query = Self.query
        query[kSecUseAuthenticationContext as String] = context
        let status = SecItemCopyMatching(query as CFDictionary, nil)
        return status == errSecSuccess || status == errSecInteractionNotAllowed
    }

    func authenticate(reason: String) async throws {
        _ = try await authenticatedContext(reason: reason)
    }

    func store(_ tokens: SessionTokens) throws {
        // `biometryCurrentSet`: cadastrar outro rosto/digital invalida o item.
        guard let access = SecAccessControlCreateWithFlags(
            nil, kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly, .biometryCurrentSet, nil
        ) else { throw SessionStorageError() }
        clear()
        var attributes = Self.query
        attributes[kSecAttrAccessControl as String] = access
        attributes[kSecValueData as String] = try JSONEncoder().encode(tokens)
        guard SecItemAdd(attributes as CFDictionary, nil) == errSecSuccess else { throw SessionStorageError() }
    }

    func retrieve(reason: String) async throws -> SessionTokens? {
        let context = try await authenticatedContext(reason: reason)
        var query = Self.query
        query[kSecReturnData as String] = true
        query[kSecUseAuthenticationContext as String] = context
        var result: AnyObject?
        switch SecItemCopyMatching(query as CFDictionary, &result) {
        case errSecSuccess:
            guard let data = result as? Data else { throw SessionStorageError() }
            return try JSONDecoder().decode(SessionTokens.self, from: data)
        case errSecItemNotFound, errSecAuthFailed:
            return nil
        case errSecUserCanceled:
            throw BiometricLoginError.cancelled
        default:
            throw SessionStorageError()
        }
    }

    func clear() {
        SecItemDelete(Self.query as CFDictionary)
    }

    /// O mesmo contexto autenticado é reutilizado na leitura do Keychain: um único pedido de Face ID.
    private func authenticatedContext(reason: String) async throws -> LAContext {
        let context = LAContext()
        // Sem "Digitar senha": a alternativa é o próprio formulário de login.
        context.localizedFallbackTitle = ""
        do {
            _ = try await context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: reason)
            return context
        } catch let error as LAError {
            switch error.code {
            case .userCancel, .appCancel, .systemCancel, .userFallback:
                throw BiometricLoginError.cancelled
            case .biometryNotAvailable, .biometryNotEnrolled, .biometryLockout, .passcodeNotSet:
                throw BiometricLoginError.unavailable(kind)
            default:
                throw BiometricLoginError.failed(kind)
            }
        }
    }
}

/// Qual conta ativou o login biométrico neste aparelho. Guardar o id (e não um booleano) impede
/// que a escolha de uma conta valha para outra que entre depois.
struct BiometricLoginPreference {
    private static let key = "biometric_login_user_id"
    let defaults: UserDefaults

    func isEnabled(for userId: String?) -> Bool {
        guard let userId else { return false }
        return defaults.string(forKey: Self.key) == userId
    }

    func enable(for userId: String) { defaults.set(userId, forKey: Self.key) }
    func disable() { defaults.removeObject(forKey: Self.key) }
}
