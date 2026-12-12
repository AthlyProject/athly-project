import SwiftUI

/// Passo 3 (final) do fluxo de "esqueci minha senha": define a nova senha usando o código já
/// confirmado em `VerifyResetCodeView`.
struct ResetPasswordView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var flow: AuthFlow
    @Environment(\.dismiss) private var dismiss

    let email: String
    let code: String

    private enum Field: Hashable, CaseIterable { case password, confirm }

    @State private var newPassword = ""
    @State private var confirmation = ""
    @State private var touched: Set<Field> = []
    @State private var didSucceed = false
    @FocusState private var focused: Field?

    private var passwordOK: Bool { newPassword.count >= 8 }

    private func error(for field: Field) -> String? {
        guard touched.contains(field) else { return nil }
        switch field {
        case .password:
            return OBValidation.newPassword(newPassword)
        case .confirm:
            if confirmation.isEmpty { return String(localized: "Repita a nova senha.") }
            return confirmation == newPassword
                ? nil
                : String(localized: "As senhas não são iguais. Digite a mesma senha nos dois campos.")
        }
    }

    var body: some View {
        Group {
            if didSucceed { success } else { form }
        }
        .animation(.easeOut(duration: 0.24), value: didSucceed)
    }

    // MARK: - Form

    private var form: some View {
        OBScaffold {
            OBTopBar(onBack: { dismiss() })
        } content: {
            OBHeader(title: Text("Nova senha"), subtitle: Text("Escolha uma nova senha para sua conta"))

            if let message = authViewModel.errorMessage {
                OBBanner(message: message).padding(.bottom, 16)
            }

            VStack(spacing: 16) {
                OBTextField(label: Text("Nova senha"), text: $newPassword, kind: .newPassword,
                            error: error(for: .password),
                            hint: passwordOK ? Text("✓ Senha com pelo menos 8 caracteres") : Text("A senha deve ter pelo menos 8 caracteres"),
                            hintIsOK: passwordOK,
                            focus: $focused, field: .password)
                    .submitLabel(.next)
                    .onSubmit { focused = .confirm }
                OBTextField(label: Text("Confirmar senha"), text: $confirmation, kind: .newPassword,
                            error: error(for: .confirm), focus: $focused, field: .confirm)
                    .submitLabel(.done)
                    .onSubmit(submit)
            }
        } footer: {
            OBPrimaryButton("Redefinir senha", isLoading: authViewModel.isLoading, action: submit)
        }
        .onChange(of: focused) { current in
            if current != .password, !newPassword.isEmpty { touched.insert(.password) }
            if current != .confirm, !confirmation.isEmpty { touched.insert(.confirm) }
        }
        .onDisappear { authViewModel.errorMessage = nil }
    }

    private func submit() {
        touched = Set(Field.allCases)
        if let first = Field.allCases.first(where: { error(for: $0) != nil }) {
            focused = first
            OB.haptic(.error)
            return
        }
        focused = nil
        Task {
            if await authViewModel.resetPassword(email: email, code: code, newPassword: newPassword) {
                OB.haptic(.success)
                didSucceed = true
            }
        }
    }

    // MARK: - Sucesso

    private var success: some View {
        OBScaffold {
            Color.clear.frame(height: 52)
        } content: {
            OBSuccessHeader(
                title: Text("Senha atualizada"),
                message: Text("Sua senha foi redefinida. Faça login novamente com a nova senha.")
            )
            .padding(.top, 72)
        } footer: {
            OBPrimaryButton("Ir para o login") {
                flow.lastEmail = email
                flow.reset(to: [.login])
                flow.showToast(String(localized: "Senha atualizada. Entre com a nova senha."))
            }
        }
    }
}
