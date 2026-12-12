import SwiftUI
import UIKit
import AuthenticationServices

// MARK: - Tokens
//
// Atalhos para os tokens compartilhados com as landing pages (design-system/tokens.json →
// DesignTokens.swift). Nada aqui define valor próprio, exceto o texto sobre a foto de boas-vindas.

enum OB {
    enum C {
        static let bg            = AthlyTheme.Color.bg
        static let surface       = AthlyTheme.Color.surface
        static let card          = AthlyTheme.Color.card
        static let card2         = AthlyTheme.Color.card2
        static let border        = AthlyTheme.Color.border
        static let borderMid     = AthlyTheme.Color.borderMid
        static let text          = AthlyTheme.Color.text1
        static let text2         = AthlyTheme.Color.text2
        static let text3         = AthlyTheme.Color.text3
        static let textOnPhoto   = Color(hex: "#CBD5E1")
        static let primary       = AthlyTheme.Color.primary
        static let primaryInk    = AthlyTheme.Color.primaryInk
        static let primarySoft   = AthlyTheme.Color.primarySoft
        static let primaryBorder = AthlyTheme.Color.primaryB
        static let secondary     = AthlyTheme.Color.violet
        static let success       = AthlyTheme.Color.success
        static let successSoft   = AthlyTheme.Color.successSoft
        static let error         = AthlyTheme.Color.danger
        static let errorInk      = AthlyTheme.Color.dangerInk
        static let errorSoft     = AthlyTheme.Color.dangerSoft
        static let errorText     = AthlyTheme.Color.dangerText
    }

    enum R {
        static let sm: CGFloat = AthlyTheme.Radius.sm   // 8: tiles, chips
        static let md: CGFloat = AthlyTheme.Radius.md   // 12: botões, campos, opções
        static let lg: CGFloat = AthlyTheme.Radius.lg   // 20: cards
    }

    static let hPad: CGFloat = 20

    /// Space Grotesk (AthlyTheme.Typography) com o peso mais próximo disponível no bundle.
    static func font(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        let name: String
        switch weight {
        case .bold, .heavy, .black: name = "SpaceGrotesk-Bold"
        case .semibold:             name = "SpaceGrotesk-SemiBold"
        case .medium:               name = "SpaceGrotesk-Medium"
        default:                    name = "SpaceGrotesk-Regular"
        }
        return .custom(name, size: size)
    }

    /// JetBrains Mono para valores comparáveis (pace, tempo, código, medidas).
    static func mono(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font {
        let name: String
        switch weight {
        case .bold, .heavy, .black: name = "JetBrainsMono-Bold"
        case .semibold:             name = "JetBrainsMono-SemiBold"
        case .medium:               name = "JetBrainsMono-Medium"
        default:                    name = "JetBrainsMono-Regular"
        }
        return .custom(name, size: size)
    }

    @MainActor
    static func haptic(_ type: UINotificationFeedbackGenerator.FeedbackType) {
        UINotificationFeedbackGenerator().notificationOccurred(type)
    }
}

// MARK: - Validação (mensagens do design)

enum OBValidation {
    private static let emailPattern = "^[^\\s@]+@[^\\s@]+\\.[^\\s@]{2,}$"

    static func email(_ value: String) -> String? {
        let v = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if v.isEmpty { return String(localized: "Informe seu email.") }
        return v.range(of: emailPattern, options: .regularExpression) != nil
            ? nil
            : String(localized: "Esse email parece incompleto. Confira se tem @ e o domínio, como nome@email.com.")
    }

    static func requiredPassword(_ value: String) -> String? {
        value.isEmpty ? String(localized: "Informe sua senha.") : nil
    }

    static func name(_ value: String) -> String? {
        value.trimmingCharacters(in: .whitespacesAndNewlines).count >= 2
            ? nil
            : String(localized: "Informe seu nome (pelo menos 2 letras).")
    }

    static func newPassword(_ value: String) -> String? {
        value.count >= 8
            ? nil
            : String(localized: "A senha precisa de pelo menos 8 caracteres. Faltam \(8 - value.count).")
    }
}

// MARK: - Navegação do fluxo de conta

/// Pilha de navegação do fluxo deslogado (boas-vindas → entrar / criar conta / esqueci a senha).
@MainActor
final class AuthFlow: ObservableObject {
    enum Route: Hashable {
        case login
        case register
        case registerConsent
        case forgot
        case verify(email: String)
        case reset(email: String, code: String)
    }

    struct PendingRegistration {
        let name: String
        let email: String
        let password: String
    }

    @Published var path: [Route] = []
    @Published var toast: OBToastMessage?
    /// Último email digitado — pré-preenche entrar / esqueci a senha.
    var lastEmail = ""
    /// Dados do cadastro por email, enviados só depois do aceite dos Termos/Privacidade.
    var pendingRegistration: PendingRegistration?

    func push(_ route: Route) { path.append(route) }

    /// Troca a tela atual sem empilhar (ex.: "Não tem conta? Criar conta" a partir do login).
    func replaceTop(with route: Route) {
        if path.isEmpty { path = [route] } else { path[path.count - 1] = route }
    }

    func reset(to routes: [Route] = []) { path = routes }

    func showToast(_ text: String, icon: String = "checkmark.circle") {
        toast = OBToastMessage(icon: icon, text: text)
    }
}

// MARK: - Scaffold (barra superior · conteúdo rolável · rodapé fixo)

struct OBScaffold<Top: View, Content: View, Footer: View>: View {
    @ViewBuilder var top: () -> Top
    @ViewBuilder var content: () -> Content
    @ViewBuilder var footer: () -> Footer

    var body: some View {
        VStack(spacing: 0) {
            top()
            ScrollView {
                VStack(alignment: .leading, spacing: 0) { content() }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, OB.hPad)
                    .padding(.top, 8)
                    .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                VStack(spacing: 8) { footer() }
                    .padding(.horizontal, OB.hPad)
                    .padding(.top, 12)
                    .padding(.bottom, 16)
                    .background(OB.C.bg)
            }
        }
        .foregroundStyle(OB.C.text)
        .background(OB.C.bg.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }
}

// MARK: - Barra superior

struct OBBackButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "chevron.left")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(OB.C.primaryInk)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Voltar"))
    }
}

struct OBTopBar<Trailing: View>: View {
    var onBack: (() -> Void)?
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 0) {
            if let onBack {
                OBBackButton(action: onBack)
            } else {
                Color.clear.frame(width: 44, height: 44)
            }
            Spacer(minLength: 0)
            trailing()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
        .frame(minHeight: 52)
    }
}

extension OBTopBar where Trailing == EmptyView {
    init(onBack: (() -> Void)? = nil) {
        self.onBack = onBack
        self.trailing = { EmptyView() }
    }
}

// MARK: - Cabeçalho

struct OBLogo: View {
    var size: CGFloat

    var body: some View {
        Image("AthlyLogo")
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.225, style: .continuous))
            .accessibilityHidden(true)
    }
}

struct OBHeader: View {
    let title: Text
    var subtitle: Text? = nil
    var showsLogo = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if showsLogo {
                OBLogo(size: 56).padding(.bottom, 20)
            }
            title
                .font(OB.font(30, .bold))
                .tracking(-0.75)
                .lineSpacing(2)
                .foregroundStyle(OB.C.text)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if let subtitle {
                subtitle
                    .font(OB.font(16))
                    .foregroundStyle(OB.C.text2)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 24)
    }
}

// MARK: - Botões

struct OBButtonStyle: ButtonStyle {
    enum Kind { case primary, secondary }
    var kind: Kind = .primary

    func makeBody(configuration: Configuration) -> some View {
        OBButtonBody(kind: kind, configuration: configuration)
    }
}

private struct OBButtonBody: View {
    let kind: OBButtonStyle.Kind
    let configuration: ButtonStyleConfiguration
    @Environment(\.isEnabled) private var isEnabled

    private var pressed: Bool { configuration.isPressed && isEnabled }

    private var foreground: Color {
        guard isEnabled else { return OB.C.text3 }
        return kind == .primary ? AthlyTheme.Color.onGrad : OB.C.text
    }

    private var stroke: Color {
        guard isEnabled else { return OB.C.border }
        guard kind == .secondary else { return .clear }
        return pressed ? OB.C.primaryBorder : OB.C.borderMid
    }

    @ViewBuilder private var background: some View {
        let shape = RoundedRectangle(cornerRadius: OB.R.md, style: .continuous)
        if !isEnabled {
            shape.fill(OB.C.card2)
        } else if kind == .primary {
            // Landing `.btn--primary`: gradiente sob um véu de 22% do fundo, sem brilho.
            ZStack {
                shape.fill(AthlyTheme.Gradient.grad)
                shape.fill(AthlyTheme.Color.gradVeil)
            }
        } else {
            shape.fill(pressed ? OB.C.card2 : OB.C.card)
        }
    }

    var body: some View {
        configuration.label
            .font(OB.font(16, .semibold))
            .foregroundStyle(foreground)
            .tint(foreground)
            .frame(maxWidth: .infinity, minHeight: 52)
            .padding(.horizontal, 16)
            .background(background)
            .overlay(
                RoundedRectangle(cornerRadius: OB.R.md, style: .continuous)
                    .strokeBorder(stroke, lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: OB.R.md, style: .continuous))
            .scaleEffect(pressed ? 0.98 : 1)
            .animation(AthlyTheme.Motion.easeOut(AthlyTheme.Motion.dFast), value: pressed)
    }
}

/// Botão de ação principal. Durante `isLoading` troca o rótulo por um spinner e ignora toques.
struct OBPrimaryButton: View {
    let title: Text
    var systemImage: String? = nil
    var isLoading = false
    var kind: OBButtonStyle.Kind = .primary
    let action: () -> Void

    init(_ key: LocalizedStringKey, systemImage: String? = nil, isLoading: Bool = false,
         kind: OBButtonStyle.Kind = .primary, action: @escaping () -> Void) {
        self.title = Text(key)
        self.systemImage = systemImage
        self.isLoading = isLoading
        self.kind = kind
        self.action = action
    }

    init(text: Text, systemImage: String? = nil, isLoading: Bool = false,
         kind: OBButtonStyle.Kind = .primary, action: @escaping () -> Void) {
        self.title = text
        self.systemImage = systemImage
        self.isLoading = isLoading
        self.kind = kind
        self.action = action
    }

    var body: some View {
        Button {
            guard !isLoading else { return }
            action()
        } label: {
            HStack(spacing: 8) {
                if isLoading {
                    ProgressView()
                } else {
                    title
                    if let systemImage {
                        Image(systemName: systemImage).font(.system(size: 16, weight: .semibold))
                    }
                }
            }
        }
        .buttonStyle(OBButtonStyle(kind: kind))
        .accessibilityLabel(isLoading ? Text("Carregando") : title)
    }
}

/// Link textual (tinta primária, área de toque de 44pt).
struct OBLinkButton: View {
    let title: Text
    var size: CGFloat = 14
    let action: () -> Void

    init(_ key: LocalizedStringKey, size: CGFloat = 14, action: @escaping () -> Void) {
        self.title = Text(key)
        self.size = size
        self.action = action
    }

    init(text: Text, size: CGFloat = 14, action: @escaping () -> Void) {
        self.title = text
        self.size = size
        self.action = action
    }

    var body: some View {
        OBLinkBody(title: title, size: size, action: action)
    }
}

private struct OBLinkBody: View {
    let title: Text
    let size: CGFloat
    let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            title
                .font(OB.font(size, .semibold))
                .foregroundStyle(isEnabled ? OB.C.primaryInk : OB.C.text3)
                .padding(.horizontal, 4)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// "Não tem conta? Criar conta"
struct OBAltLine: View {
    let prompt: Text
    let action: Text
    let onTap: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            prompt
                .font(OB.font(14))
                .foregroundStyle(OB.C.text2)
            OBLinkButton(text: action, action: onTap)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Login social

/// Apple (botão oficial, estilo branco) + Google, no tamanho e raio dos botões do design.
struct OBSocialButtons: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    var appleLabel: SignInWithAppleButton.Label = .continue

    var body: some View {
        VStack(spacing: 12) {
            SignInWithAppleButton(appleLabel) { request in
                request.requestedScopes = [.fullName, .email]
            } onCompletion: { result in
                switch result {
                case .success(let auth):
                    guard let credential = auth.credential as? ASAuthorizationAppleIDCredential else { return }
                    // Conta nova sem aceite → `pendingSocialSignIn` abre a tela de Termos/Privacidade.
                    Task { await authViewModel.signInWithApple(credential: credential) }
                case .failure(let error):
                    if (error as? ASAuthorizationError)?.code != .canceled {
                        Task { @MainActor in authViewModel.errorMessage = error.localizedDescription }
                    }
                }
            }
            .signInWithAppleButtonStyle(.white)
            .frame(height: 52)
            .clipShape(RoundedRectangle(cornerRadius: OB.R.md, style: .continuous))

            Button {
                Task { await authViewModel.signInWithGoogle() }
            } label: {
                HStack(spacing: 8) {
                    Image("GoogleLogo")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 18, height: 18)
                        .accessibilityHidden(true)
                    Text("Continuar com Google")
                }
            }
            .buttonStyle(OBButtonStyle(kind: .secondary))
        }
    }
}

struct OBOrDivider: View {
    var body: some View {
        HStack(spacing: 12) {
            Rectangle().fill(OB.C.borderMid).frame(height: 1)
            Text("ou")
                .font(OB.font(12))
                .textCase(.uppercase)
                .tracking(1)
                .foregroundStyle(OB.C.text3)
                .fixedSize()
            Rectangle().fill(OB.C.borderMid).frame(height: 1)
        }
        .padding(.vertical, 20)
        .accessibilityHidden(true)
    }
}

// MARK: - Campos

enum OBFieldKind {
    case text, name, email, password, newPassword, decimal, numbersAndPunctuation

    var isSecure: Bool { self == .password || self == .newPassword }
}

/// Mensagem de erro abaixo de um campo (ícone + texto em vermelho claro).
struct OBFieldError: View {
    let message: String

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "exclamationmark.circle")
                .font(.system(size: 13, weight: .medium))
                .padding(.top, 1)
            Text(message)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(OB.font(12, .medium))
        .foregroundStyle(OB.C.errorInk)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Contorno do controle: borda média, azul com anel de foco, vermelho quando inválido.
struct OBControlChrome: ViewModifier {
    var isFocused: Bool
    var isInvalid: Bool
    var cornerRadius: CGFloat = OB.R.md

    func body(content: Content) -> some View {
        content
            .background(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).fill(OB.C.surface))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(isInvalid ? OB.C.error : (isFocused ? OB.C.primary : OB.C.borderMid), lineWidth: 1)
            )
            .background(
                RoundedRectangle(cornerRadius: cornerRadius + 1.5, style: .continuous)
                    .stroke(OB.C.primary.opacity(isFocused && !isInvalid ? 0.22 : 0), lineWidth: 6)
            )
            .animation(.easeOut(duration: 0.16), value: isFocused)
            .animation(.easeOut(duration: 0.16), value: isInvalid)
    }
}

extension View {
    func obControl(focused: Bool = false, invalid: Bool = false, cornerRadius: CGFloat = OB.R.md) -> some View {
        modifier(OBControlChrome(isFocused: focused, isInvalid: invalid, cornerRadius: cornerRadius))
    }
}

struct OBTextField<Field: Hashable>: View {
    let label: Text
    @Binding var text: String
    /// Texto já localizado (exibido literalmente — evita que emails virem links).
    var placeholder: String = ""
    var kind: OBFieldKind = .text
    var error: String? = nil
    var hint: Text? = nil
    var hintIsOK = false
    var suffix: Text? = nil
    let focus: FocusState<Field?>.Binding
    let field: Field

    @State private var reveal = false

    private var isFocused: Bool { focus.wrappedValue == field }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            label
                .font(OB.font(14, .semibold))
                .foregroundStyle(OB.C.text)

            HStack(spacing: 0) {
                input
                    .font(OB.font(16))
                    .foregroundStyle(OB.C.text)
                    .tint(OB.C.primary)
                    .focused(focus, equals: field)
                    .padding(.horizontal, 16)
                    .frame(minHeight: 50)

                if let suffix {
                    suffix
                        .font(OB.font(14))
                        .foregroundStyle(OB.C.text2)
                        .padding(.trailing, 16)
                }

                if kind.isSecure {
                    Button { reveal.toggle() } label: {
                        Image(systemName: reveal ? "eye.slash" : "eye")
                            .font(.system(size: 16))
                            .foregroundStyle(OB.C.text2)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(.trailing, 4)
                    .accessibilityLabel(reveal ? Text("Ocultar senha") : Text("Mostrar senha"))
                }
            }
            .frame(minHeight: 52)
            .obControl(focused: isFocused, invalid: error != nil)
            .contentShape(Rectangle())
            .onTapGesture { focus.wrappedValue = field }

            if let error {
                OBFieldError(message: error)
            } else if let hint {
                hint
                    .font(OB.font(12))
                    .foregroundStyle(hintIsOK ? OB.C.success : OB.C.text2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var prompt: Text {
        Text(verbatim: placeholder).foregroundColor(OB.C.text3)
    }

    @ViewBuilder
    private var input: some View {
        switch kind {
        case .password, .newPassword:
            Group {
                if reveal {
                    TextField("", text: $text, prompt: prompt)
                } else {
                    SecureField("", text: $text, prompt: prompt)
                }
            }
            .textContentType(kind == .newPassword ? .newPassword : .password)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
        case .email:
            TextField("", text: $text, prompt: prompt)
                .textContentType(.emailAddress)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
        case .name:
            TextField("", text: $text, prompt: prompt)
                .textContentType(.name)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
        case .decimal:
            TextField("", text: $text, prompt: prompt)
                .keyboardType(.decimalPad)
        case .numbersAndPunctuation:
            TextField("", text: $text, prompt: prompt)
                .keyboardType(.numbersAndPunctuation)
                .autocorrectionDisabled()
        case .text:
            TextField("", text: $text, prompt: prompt)
        }
    }
}

// MARK: - Avisos

struct OBBanner: View {
    let message: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "exclamationmark.circle")
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(OB.C.errorInk)
                .padding(.top, 1)
            Text(message)
                .font(OB.font(14))
                .foregroundStyle(OB.C.errorText)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 16)
        .background(RoundedRectangle(cornerRadius: OB.R.md, style: .continuous).fill(OB.C.errorSoft))
        .accessibilityElement(children: .combine)
    }
}

struct OBToastMessage: Identifiable, Equatable {
    let id = UUID()
    let icon: String
    let text: String
}

private struct OBToastModifier: ViewModifier {
    @Binding var toast: OBToastMessage?

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if let toast {
                    HStack(spacing: 12) {
                        Image(systemName: toast.icon)
                            .font(.system(size: 19, weight: .medium))
                            .foregroundStyle(OB.C.primaryInk)
                        Text(toast.text)
                            .font(OB.font(14, .semibold))
                            .foregroundStyle(OB.C.text)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 12)
                    .padding(.horizontal, 16)
                    .background(RoundedRectangle(cornerRadius: OB.R.md, style: .continuous).fill(OB.C.card2))
                    .overlay(
                        RoundedRectangle(cornerRadius: OB.R.md, style: .continuous)
                            .strokeBorder(OB.C.borderMid, lineWidth: 1)
                    )
                    .shadow(color: .black.opacity(0.6), radius: 15, y: 12)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 96)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .id(toast.id)
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.updatesFrequently)
                }
            }
            .animation(.easeOut(duration: 0.24), value: toast)
            .task(id: toast?.id) {
                guard toast != nil else { return }
                if let text = toast?.text {
                    UIAccessibility.post(notification: .announcement, argument: text)
                }
                try? await Task.sleep(nanoseconds: 2_800_000_000)
                guard !Task.isCancelled else { return }
                toast = nil
            }
    }
}

extension View {
    func obToast(_ toast: Binding<OBToastMessage?>) -> some View {
        modifier(OBToastModifier(toast: toast))
    }
}

// MARK: - Seleção

/// Cartão de opção (rádio/checkbox): superfície, borda azul + fundo suave quando selecionado.
struct OBChoiceChrome: ViewModifier {
    var selected: Bool
    var minHeight: CGFloat = 52

    func body(content: Content) -> some View {
        content
            .frame(maxWidth: .infinity, minHeight: minHeight)
            .background(
                RoundedRectangle(cornerRadius: OB.R.md, style: .continuous)
                    .fill(selected ? OB.C.primarySoft : OB.C.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: OB.R.md, style: .continuous)
                    .strokeBorder(selected ? OB.C.primary : OB.C.borderMid, lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: OB.R.md, style: .continuous))
            .animation(.easeOut(duration: 0.16), value: selected)
    }
}

extension View {
    func obChoice(selected: Bool, minHeight: CGFloat = 52) -> some View {
        modifier(OBChoiceChrome(selected: selected, minHeight: minHeight))
    }
}

struct OBTick: View {
    let selected: Bool

    var body: some View {
        Image(systemName: "checkmark.circle")
            .font(.system(size: 20, weight: .regular))
            .foregroundStyle(selected ? OB.C.primaryInk : .clear)
            .accessibilityHidden(true)
    }
}

/// Ícone em quadrado arredondado colorido (opções de objetivo/tipo).
struct OBIconTile: View {
    let systemName: String
    let color: Color
    var background: Color? = nil

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(color)
            .frame(width: 44, height: 44)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(background ?? color.opacity(0.14)))
            .accessibilityHidden(true)
    }
}

/// Opção com ícone/ponto, título, descrição e marca de seleção.
struct OBOptionRow<Leading: View>: View {
    let title: String
    let detail: String
    let selected: Bool
    @ViewBuilder var leading: () -> Leading
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                leading()
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(OB.font(16, .semibold))
                        .foregroundStyle(OB.C.text)
                    Text(detail)
                        .font(OB.font(14))
                        .foregroundStyle(OB.C.text2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                OBTick(selected: selected)
            }
            .multilineTextAlignment(.leading)
            .padding(.vertical, 12)
            .padding(.horizontal, 16)
            .obChoice(selected: selected)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct OBCheckbox: View {
    @Binding var isOn: Bool
    let label: Text

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Button { isOn.toggle() } label: {
                ZStack {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(isOn ? OB.C.primary : .clear)
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(isOn ? OB.C.primary : OB.C.text3, lineWidth: 2)
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(isOn ? Color.white : .clear)
                }
                .frame(width: 24, height: 24)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.leading, -10)
            .padding(.vertical, -10)
            .accessibilityLabel(label)
            .accessibilityAddTraits(isOn ? .isSelected : [])
            .animation(.easeOut(duration: 0.16), value: isOn)

            label
                .font(OB.font(14))
                .foregroundStyle(OB.C.text)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 8)
        .frame(minHeight: 44)
    }
}

struct OBProgressSegments: View {
    let count: Int
    let current: Int

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<count, id: \.self) { i in
                Capsule()
                    .fill(i <= current ? OB.C.primary : Color.white.opacity(0.10))
                    .frame(height: 4)
            }
        }
        .animation(.easeOut(duration: 0.24), value: current)
        .accessibilityHidden(true)
    }
}

// MARK: - Sucesso

struct OBSuccessBadge: View {
    @State private var appeared = false

    var body: some View {
        Image(systemName: "checkmark")
            .font(.system(size: 38, weight: .bold))
            .foregroundStyle(OB.C.success)
            .frame(width: 96, height: 96)
            .background(Circle().fill(OB.C.successSoft))
            .scaleEffect(appeared ? 1 : 0.8)
            .opacity(appeared ? 1 : 0)
            .onAppear { withAnimation(.easeOut(duration: 0.24)) { appeared = true } }
            .accessibilityHidden(true)
    }
}

struct OBSuccessHeader: View {
    let title: Text
    let message: Text

    var body: some View {
        VStack(spacing: 0) {
            OBSuccessBadge().padding(.bottom, 24)
            title
                .font(OB.font(28, .bold))
                .tracking(-0.5)
                .foregroundStyle(OB.C.text)
                .accessibilityAddTraits(.isHeader)
            message
                .font(OB.font(16))
                .foregroundStyle(OB.C.text2)
                .lineSpacing(3)
                .padding(.top, 8)
                .frame(maxWidth: 300)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Shake (código incorreto)

struct OBShakeEffect: GeometryEffect {
    var animatableData: CGFloat

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 6 * sin(animatableData * .pi * 2), y: 0))
    }
}
