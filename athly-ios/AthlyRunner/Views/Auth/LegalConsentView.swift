import SwiftUI

/// Documentos legais publicados no site (fonte única: athly-frontend/src/config/legalContent.ts).
enum LegalDocument: String, Identifiable, CaseIterable {
    case terms
    case privacy

    var id: String { rawValue }

    var url: URL {
        switch self {
        case .terms: return URL(string: "https://athlyproject.app/terms")!
        case .privacy: return URL(string: "https://athlyproject.app/privacy")!
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .terms: return "Termos de Uso"
        case .privacy: return "Política de Privacidade"
        }
    }

    init?(url: URL) {
        guard let match = Self.allCases.first(where: { $0.url.path == url.path && $0.url.host == url.host }) else {
            return nil
        }
        self = match
    }
}

// MARK: - Links in-app

/// Abre os links dos documentos legais (em `Text` com markdown) numa folha com o web view do
/// app, em vez de sair para o Safari. Outros links seguem o comportamento padrão.
private struct LegalDocumentLinksModifier: ViewModifier {
    @State private var openDocument: LegalDocument?

    func body(content: Content) -> some View {
        content
            .tint(AthlyTheme.Color.primary)
            .environment(\.openURL, OpenURLAction { url in
                guard let document = LegalDocument(url: url) else { return .systemAction }
                openDocument = document
                return .handled
            })
            .sheet(item: $openDocument) { document in
                NavigationStack {
                    AthlyWebView(url: document.url)
                        .navigationTitle(document.title)
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Fechar") { openDocument = nil }
                            }
                        }
                }
            }
    }
}

extension View {
    func legalDocumentLinks() -> some View {
        modifier(LegalDocumentLinksModifier())
    }
}

// MARK: - Checkboxes

/// Os dois aceites obrigatórios e independentes (Termos, Privacidade), cada um com link para o
/// documento.
struct LegalConsentChecklist: View {
    @Binding var termsAccepted: Bool
    @Binding var privacyAccepted: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            OBCheckbox(
                isOn: $termsAccepted,
                label: Text("Li e aceito os [Termos de Uso](https://athlyproject.app/terms) da Athly")
            )
            OBCheckbox(
                isOn: $privacyAccepted,
                label: Text("Li e aceito a [Política de Privacidade](https://athlyproject.app/privacy) da Athly")
            )
        }
        .tint(OB.C.primaryInk)
        .legalDocumentLinks()
    }
}

// MARK: - Tela de aceite

/// Aceite explícito de Termos + Privacidade: cadastro por email (antes de criar a conta), login
/// social que criaria uma conta nova e contas sem aceite registrado da versão vigente.
struct LegalConsentView: View {
    let subtitle: LocalizedStringKey
    let cancelTitle: LocalizedStringKey
    let onAccept: () async -> Void
    let onCancel: () -> Void

    @EnvironmentObject var authViewModel: AuthViewModel
    @State private var termsAccepted = false
    @State private var privacyAccepted = false
    @State private var isSubmitting = false

    private var bothAccepted: Bool { termsAccepted && privacyAccepted }

    var body: some View {
        OBScaffold {
            topBar
        } content: {
            Text(subtitle)
                .font(OB.font(16))
                .foregroundStyle(OB.C.text2)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, 16)

            documents
                .padding(.bottom, 16)

            if let error = authViewModel.errorMessage {
                OBBanner(message: error).padding(.bottom, 12)
            }

            LegalConsentChecklist(termsAccepted: $termsAccepted, privacyAccepted: $privacyAccepted)
        } footer: {
            OBPrimaryButton("Aceitar e continuar", isLoading: isSubmitting) {
                Task {
                    isSubmitting = true
                    await onAccept()
                    isSubmitting = false
                }
            }
            .disabled(!bothAccepted)

            if !bothAccepted {
                Text("Marque as duas opções para continuar")
                    .font(OB.font(12))
                    .foregroundStyle(OB.C.text2)
                    .frame(maxWidth: .infinity)
            }
        }
        .onAppear { authViewModel.errorMessage = nil }
    }

    private var topBar: some View {
        HStack(spacing: 0) {
            Color.clear.frame(width: 104, height: 44)
            Text("Termos e Privacidade")
                .font(OB.font(17, .semibold))
                .foregroundStyle(OB.C.text)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity)
                .accessibilityAddTraits(.isHeader)
            Button(action: onCancel) {
                Text(cancelTitle)
                    .font(OB.font(16, .medium))
                    .foregroundStyle(OB.C.primaryInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(width: 104, height: 44, alignment: .trailing)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(isSubmitting)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
        .frame(minHeight: 52)
    }

    /// Os documentos completos, abertos no web view do app.
    private var documents: some View {
        VStack(spacing: 0) {
            LegalDocumentRow(document: .terms, icon: "doc.text")
            Rectangle().fill(OB.C.border).frame(height: 1).padding(.leading, 56)
            LegalDocumentRow(document: .privacy, icon: "lock.shield")
        }
        .background(RoundedRectangle(cornerRadius: OB.R.lg, style: .continuous).fill(OB.C.surface))
        .overlay(
            RoundedRectangle(cornerRadius: OB.R.lg, style: .continuous)
                .strokeBorder(OB.C.border, lineWidth: 1)
        )
        .legalDocumentLinks()
    }
}

private struct LegalDocumentRow: View {
    let document: LegalDocument
    let icon: String
    @Environment(\.openURL) private var openURL

    var body: some View {
        Button { openURL(document.url) } label: {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(OB.C.primaryInk)
                    .frame(width: 28)
                Text(document.title)
                    .font(OB.font(16, .semibold))
                    .foregroundStyle(OB.C.text)
                Spacer(minLength: 8)
                Text("Ler")
                    .font(OB.font(14))
                    .foregroundStyle(OB.C.text2)
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(OB.C.text3)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
