import SwiftUI

struct LoginView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var flow: AuthFlow
    @Environment(\.dismiss) private var dismiss

    private enum Field: Hashable, CaseIterable { case email, password }

    @State private var email = ""
    @State private var password = ""
    @State private var touched: Set<Field> = []
    @FocusState private var focused: Field?

    private func error(for field: Field) -> String? {
        guard touched.contains(field) else { return nil }
        switch field {
        case .email:    return OBValidation.email(email)
        case .password: return OBValidation.requiredPassword(password)
        }
    }

    var body: some View {
        OBScaffold {
            OBTopBar(onBack: { dismiss() })
        } content: {
            OBHeader(title: Text("Bem-vindo de volta"), subtitle: Text("Continue de onde parou"), showsLogo: true)

            if authViewModel.canLoginWithBiometrics {
                OBPrimaryButton("Entrar com \(authViewModel.biometryKind.displayName)",
                                systemImage: authViewModel.biometryKind.systemImage,
                                isLoading: authViewModel.isLoading) {
                    focused = nil
                    Task { await authViewModel.loginWithBiometrics() }
                }
                .accessibilityIdentifier("login.biometric")
                .padding(.bottom, 12)
            }

            OBSocialButtons(appleLabel: .continue)
            OBOrDivider()

            if let message = authViewModel.errorMessage {
                OBBanner(message: message).padding(.bottom, 16)
            }

            VStack(spacing: 16) {
                OBTextField(label: Text("Email"), text: $email, placeholder: "voce@email.com", kind: .email,
                            error: error(for: .email), focus: $focused, field: .email)
                    .submitLabel(.next)
                    .onSubmit { focused = .password }
                OBTextField(label: Text("Senha"), text: $password, kind: .password,
                            error: error(for: .password), focus: $focused, field: .password)
                    .submitLabel(.go)
                    .onSubmit(submit)
            }

            HStack {
                Spacer()
                OBLinkButton("Esqueceu sua senha?") {
                    flow.lastEmail = email
                    flow.push(.forgot)
                }
            }
            .padding(.top, 4)
        } footer: {
            OBPrimaryButton("Entrar", isLoading: authViewModel.isLoading, action: submit)
            OBAltLine(prompt: Text("Não tem conta?"), action: Text("Criar conta")) {
                flow.replaceTop(with: .register)
            }
        }
        .onAppear { if email.isEmpty { email = flow.lastEmail } }
        .onChange(of: focused) { current in
            touched.formUnion(Field.allCases.filter { $0 != current && !value(of: $0).isEmpty })
        }
        .onChange(of: email) { _ in authViewModel.errorMessage = nil }
        .onChange(of: password) { _ in authViewModel.errorMessage = nil }
        .onDisappear { authViewModel.errorMessage = nil }
    }

    private func value(of field: Field) -> String {
        field == .email ? email : password
    }

    private func submit() {
        touched = Set(Field.allCases)
        if let first = Field.allCases.first(where: { error(for: $0) != nil }) {
            focused = first
            OB.haptic(.error)
            return
        }
        focused = nil
        flow.lastEmail = email
        let trimmed = email.trimmingCharacters(in: .whitespacesAndNewlines)
        Task { await authViewModel.login(email: trimmed, password: password) }
    }
}
