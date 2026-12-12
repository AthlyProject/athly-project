import SwiftUI

/// Cadastro por email. A conta só é criada depois do aceite dos Termos/Privacidade
/// (`AuthFlow.Route.registerConsent`); Apple/Google pedem o aceite via `pendingSocialSignIn`.
struct RegisterView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var flow: AuthFlow
    @Environment(\.dismiss) private var dismiss

    private enum Field: Hashable, CaseIterable { case name, email, password }

    @State private var name = ""
    @State private var email = ""
    @State private var password = ""
    @State private var touched: Set<Field> = []
    @FocusState private var focused: Field?

    private func error(for field: Field) -> String? {
        guard touched.contains(field) else { return nil }
        switch field {
        case .name:     return OBValidation.name(name)
        case .email:    return OBValidation.email(email)
        case .password: return OBValidation.newPassword(password)
        }
    }

    private var passwordOK: Bool { password.count >= 8 }

    var body: some View {
        OBScaffold {
            OBTopBar(onBack: { dismiss() })
        } content: {
            OBHeader(title: Text("Criar conta"), subtitle: Text("Comece seu plano de treino com IA"))

            OBSocialButtons(appleLabel: .signUp)
            OBOrDivider()

            if let message = authViewModel.errorMessage {
                OBBanner(message: message).padding(.bottom, 16)
            }

            VStack(spacing: 16) {
                OBTextField(label: Text("Nome"), text: $name, placeholder: String(localized: "Como você quer ser chamado"), kind: .name,
                            error: error(for: .name), focus: $focused, field: .name)
                    .submitLabel(.next)
                    .onSubmit { focused = .email }
                OBTextField(label: Text("Email"), text: $email, placeholder: "voce@email.com", kind: .email,
                            error: error(for: .email), focus: $focused, field: .email)
                    .submitLabel(.next)
                    .onSubmit { focused = .password }
                OBTextField(label: Text("Senha"), text: $password, kind: .newPassword,
                            error: error(for: .password),
                            hint: passwordOK ? Text("✓ Senha com pelo menos 8 caracteres") : Text("A senha deve ter pelo menos 8 caracteres"),
                            hintIsOK: passwordOK,
                            focus: $focused, field: .password)
                    .submitLabel(.go)
                    .onSubmit(submit)
            }
        } footer: {
            OBPrimaryButton("Criar conta", action: submit)
            OBAltLine(prompt: Text("Já tem conta?"), action: Text("Entrar")) {
                flow.replaceTop(with: .login)
            }
        }
        .onChange(of: focused) { current in
            touched.formUnion(Field.allCases.filter { $0 != current && !value(of: $0).isEmpty })
        }
        .onChange(of: email) { _ in authViewModel.errorMessage = nil }
        .onDisappear { authViewModel.errorMessage = nil }
    }

    private func value(of field: Field) -> String {
        switch field {
        case .name: return name
        case .email: return email
        case .password: return password
        }
    }

    private func submit() {
        touched = Set(Field.allCases)
        if let first = Field.allCases.first(where: { error(for: $0) != nil }) {
            focused = first
            OB.haptic(.error)
            return
        }
        focused = nil
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        flow.lastEmail = trimmedEmail
        flow.pendingRegistration = .init(
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            email: trimmedEmail,
            password: password
        )
        flow.push(.registerConsent)
    }
}
