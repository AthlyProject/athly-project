import SwiftUI

/// Passo 1 do fluxo de "esqueci minha senha": pede o email e envia o código de 6 dígitos.
struct ForgotPasswordView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var flow: AuthFlow
    @Environment(\.dismiss) private var dismiss

    private enum Field: Hashable { case email }

    @State private var email = ""
    @State private var touched = false
    @FocusState private var focused: Field?

    private var emailError: String? { touched ? OBValidation.email(email) : nil }

    var body: some View {
        OBScaffold {
            OBTopBar(onBack: { dismiss() })
        } content: {
            OBHeader(
                title: Text("Esqueceu sua senha?"),
                subtitle: Text("Informe seu email e enviaremos um código para redefinir sua senha")
            )

            if let message = authViewModel.errorMessage {
                OBBanner(message: message).padding(.bottom, 16)
            }

            OBTextField(label: Text("Email"), text: $email, placeholder: "voce@email.com", kind: .email,
                        error: emailError, focus: $focused, field: .email)
                .submitLabel(.send)
                .onSubmit(submit)
        } footer: {
            OBPrimaryButton("Enviar código", isLoading: authViewModel.isLoading, action: submit)
        }
        .onAppear { if email.isEmpty { email = flow.lastEmail } }
        .onChange(of: focused) { current in if current == nil, !email.isEmpty { touched = true } }
        .onChange(of: email) { _ in authViewModel.errorMessage = nil }
        .onDisappear { authViewModel.errorMessage = nil }
    }

    private func submit() {
        touched = true
        guard emailError == nil else {
            focused = .email
            OB.haptic(.error)
            return
        }
        focused = nil
        let trimmed = email.trimmingCharacters(in: .whitespacesAndNewlines)
        Task {
            guard await authViewModel.requestPasswordReset(email: trimmed) else { return }
            flow.lastEmail = trimmed
            flow.push(.verify(email: trimmed))
            flow.showToast(String(localized: "Código enviado para \(trimmed)"))
        }
    }
}
