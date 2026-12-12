import SwiftUI

/// Raiz do fluxo deslogado: boas-vindas com foto + pilha de navegação (entrar, criar conta,
/// aceite dos termos, esqueci a senha → código → nova senha).
struct AuthWelcomeView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @StateObject private var flow = AuthFlow()

    var body: some View {
        NavigationStack(path: $flow.path) {
            welcome
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: AuthFlow.Route.self, destination: destination)
        }
        .tint(OB.C.primaryInk)
        .environmentObject(flow)
        .obToast($flow.toast)
        // Login social de alguém sem conta: pede o aceite antes de criar a conta.
        .fullScreenCover(item: $authViewModel.pendingSocialSignIn) { _ in
            LegalConsentView(
                subtitle: "Para criar sua conta, leia e aceite os Termos de Uso e a Política de Privacidade.",
                cancelTitle: "Fechar",
                onAccept: { await authViewModel.confirmPendingSocialSignIn() },
                onCancel: {
                    authViewModel.cancelPendingSocialSignIn()
                    flow.showToast(String(localized: "Cadastro pausado. Aceite os termos para continuar quando voltar."), icon: "info.circle")
                }
            )
        }
    }

    @ViewBuilder
    private func destination(_ route: AuthFlow.Route) -> some View {
        switch route {
        case .login:
            LoginView()
        case .register:
            RegisterView()
        case .registerConsent:
            LegalConsentView(
                subtitle: "Para criar sua conta, leia e aceite os Termos de Uso e a Política de Privacidade.",
                cancelTitle: "Fechar",
                onAccept: {
                    guard let pending = flow.pendingRegistration else { return }
                    await authViewModel.register(email: pending.email, password: pending.password, name: pending.name)
                    // Falhou (ex.: email já cadastrado): volta ao formulário, onde o erro aparece.
                    if !authViewModel.isAuthenticated, authViewModel.errorMessage != nil, !flow.path.isEmpty {
                        let message = authViewModel.errorMessage
                        flow.path.removeLast()
                        authViewModel.errorMessage = message
                    }
                },
                onCancel: {
                    // Volta ao formulário (dados preservados) — a conta só é criada após o aceite.
                    if !flow.path.isEmpty { flow.path.removeLast() }
                    flow.showToast(String(localized: "Cadastro pausado. Aceite os termos para continuar quando voltar."), icon: "info.circle")
                }
            )
            .toolbar(.hidden, for: .navigationBar)
        case .forgot:
            ForgotPasswordView()
        case .verify(let email):
            VerifyResetCodeView(email: email)
        case .reset(let email, let code):
            ResetPasswordView(email: email, code: code)
        }
    }

    // MARK: - Boas-vindas

    private var welcome: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            GeometryReader { proxy in
                Image("OnboardingWelcome")
                    .resizable()
                    .scaledToFill()
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .clipped()
            }
            .ignoresSafeArea()
            .accessibilityHidden(true)

            LinearGradient(
                stops: [
                    .init(color: OB.C.bg.opacity(0.78), location: 0),
                    .init(color: OB.C.bg.opacity(0.28), location: 0.22),
                    .init(color: OB.C.bg.opacity(0.12), location: 0.40),
                    .init(color: OB.C.bg.opacity(0.86), location: 0.64),
                    .init(color: OB.C.bg, location: 0.86)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    OBLogo(size: 36)
                    Text("Athly")
                        .font(OB.font(20, .heavy))
                        .tracking(-0.2)
                        .foregroundStyle(.white)
                }
                .accessibilityElement(children: .combine)

                Spacer(minLength: 24)

                (Text("Athly ") + Text("Runner").foregroundColor(OB.C.primaryInk))
                    .font(OB.font(44, .heavy))
                    .tracking(-1.5)
                    .foregroundStyle(.white)
                    .accessibilityAddTraits(.isHeader)

                Text("Treinos com IA que evoluem com você")
                    .font(OB.font(18))
                    .lineSpacing(4)
                    .foregroundStyle(OB.C.textOnPhoto)
                    .frame(maxWidth: 300, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 12)
                    .padding(.bottom, 24)

                VStack(spacing: 12) {
                    OBPrimaryButton("Criar conta grátis") { flow.push(.register) }
                    OBPrimaryButton("Já tenho uma conta", kind: .secondary) { flow.push(.login) }
                }
            }
            .padding(.horizontal, OB.hPad)
            .padding(.top, 16)
            .padding(.bottom, 16)
        }
    }
}
