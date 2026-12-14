import SwiftUI

// Blocos visuais compartilhados pelas telas de Perfil e Ajustes (design v2).

/// Rótulo de um grupo de linhas (DESIGN.md `label`: JetBrains Mono 700 12, caixa alta, 0.12em).
/// Nomeia um grupo de ajustes; nunca fica acima de um título ou de um valor.
struct AthlySectionLabel: View {
    private let key: LocalizedStringKey
    private let color: Color

    init(_ key: LocalizedStringKey, color: Color = AthlyTheme.Color.text3) {
        self.key = key
        self.color = color
    }

    var body: some View {
        Text(key)
            .athlyLabelStyle(color: color)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, AthlyTheme.Space.s4)
            .padding(.bottom, AthlyTheme.Space.s1)
            .padding(.horizontal, AthlyTheme.Space.s1)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Título de uma seção de conteúdo do Perfil, como `RunDetailSection` no Histórico.
struct AthlySectionHeading: View {
    private let key: LocalizedStringKey

    init(_ key: LocalizedStringKey) {
        self.key = key
    }

    var body: some View {
        Text(key)
            .font(AthlyTheme.Typography.semibold(17))
            .foregroundStyle(AthlyTheme.Color.text1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Iniciais do atleta num círculo neutro (`card-2` + hairline). O gradiente fica no botão primário.
struct AthlyAvatar: View {
    let name: String
    var size: CGFloat = 72

    var body: some View {
        Text(Self.initials(from: name))
            .font(AthlyTheme.Typography.heading(size * 0.36))
            .foregroundStyle(AthlyTheme.Color.text1)
            .frame(width: size, height: size)
            .background(AthlyTheme.Color.card2)
            .clipShape(Circle())
            .overlay(Circle().stroke(AthlyTheme.Color.borderMid, lineWidth: 1))
    }

    static func initials(from name: String) -> String {
        let letters = name
            .split(separator: " ")
            .prefix(2)
            .compactMap { $0.first }
            .map(String.init)
            .joined()
            .uppercased()
        return letters.isEmpty ? "A" : letters
    }
}

/// Superfície de cartão (DESIGN.md card): `surface` + hairline `border-mid`, cantos `lg`.
struct AthlySurface: ViewModifier {
    let cornerRadius: CGFloat
    let border: AnyShapeStyle
    let background: Color

    func body(content: Content) -> some View {
        content
            .background(background)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(border, lineWidth: 1)
            )
    }
}

extension View {
    /// Cartão das telas de perfil/ajustes; os padrões são os do `athlyCard()`.
    func athlySurface(
        cornerRadius: CGFloat = AthlyTheme.Radius.lg,
        background: Color = AthlyTheme.Color.surface,
        border: some ShapeStyle = AthlyTheme.Color.borderMid
    ) -> some View {
        modifier(
            AthlySurface(
                cornerRadius: cornerRadius,
                border: AnyShapeStyle(border),
                background: background
            )
        )
    }
}

/// Ícone quadrado das linhas de lista. Neutro por padrão: cor saturada só quando tem significado
/// (violeta para IA, vermelho para ações destrutivas).
struct AthlyIconTile: View {
    let systemImage: String
    var tint: Color = AthlyTheme.Color.text2
    var background: Color?
    var size: CGFloat = 30

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: size * 0.48, weight: .medium))
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(background ?? (tint == AthlyTheme.Color.text2 ? AthlyTheme.Color.card2 : tint.opacity(0.12)))
            .clipShape(RoundedRectangle(cornerRadius: AthlyTheme.Radius.sm, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// Badge de metadado (DESIGN.md badge: JetBrains Mono 600 12 em caixa alta, pílula de 28 pt).
struct AthlyChip: View {
    let text: String
    var tint: Color = AthlyTheme.Color.text2
    var background: Color = AthlyTheme.Color.card
    var border: Color = AthlyTheme.Color.borderMid

    var body: some View {
        Text(text)
            .font(AthlyTheme.Typography.mono(12))
            .textCase(.uppercase)
            .tracking(12 * 0.04)
            .foregroundStyle(tint)
            .lineLimit(1)
            .truncationMode(.tail)
            .padding(.horizontal, AthlyTheme.Space.s3)
            .frame(height: 28)
            .background(background)
            .clipShape(Capsule())
            .overlay(Capsule().stroke(border, lineWidth: 1))
    }
}

// MARK: - Lista agrupada

/// Grupo de linhas no estilo do design: um cartão único com divisórias internas.
/// As divisórias são explícitas (`AthlyRowDivider`) para espelhar o `.row + .row` do HTML.
struct AthlyListGroup<Content: View>: View {
    var border: Color = AthlyTheme.Color.border
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(spacing: 0) {
            content()
        }
        .athlySurface(border: border)
    }
}

/// Divisória de 1px entre duas linhas de um `AthlyListGroup`, recuada como as listas do iOS.
struct AthlyRowDivider: View {
    var body: some View {
        Rectangle()
            .fill(AthlyTheme.Color.border)
            .frame(height: 1)
            .padding(.leading, AthlyTheme.Space.s4)
    }
}

/// Linha de lista: ícone (opcional) + título/subtítulo + acessório (toggle, valor ou chevron).
struct AthlyListRow<Accessory: View>: View {
    var systemImage: String?
    var tint: Color = AthlyTheme.Color.text2
    var iconBackground: Color?
    let title: Text
    var titleColor: Color = AthlyTheme.Color.text1
    var subtitle: Text?
    var subtitleColor: Color = AthlyTheme.Color.text2
    @ViewBuilder var accessory: () -> Accessory

    var body: some View {
        HStack(spacing: AthlyTheme.Space.s3) {
            if let systemImage {
                AthlyIconTile(systemImage: systemImage, tint: tint, background: iconBackground)
            }

            VStack(alignment: .leading, spacing: 2) {
                title
                    .font(AthlyTheme.Typography.semibold(15))
                    .foregroundStyle(titleColor)
                if let subtitle {
                    subtitle
                        .font(AthlyTheme.Typography.body(13))
                        .foregroundStyle(subtitleColor)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            accessory()
        }
        .padding(.horizontal, AthlyTheme.Space.s4)
        .padding(.vertical, AthlyTheme.Space.s3)
        .frame(minHeight: 52)
        .contentShape(Rectangle())
    }
}

extension AthlyListRow where Accessory == EmptyView {
    init(
        systemImage: String? = nil,
        tint: Color = AthlyTheme.Color.text2,
        iconBackground: Color? = nil,
        title: Text,
        titleColor: Color = AthlyTheme.Color.text1,
        subtitle: Text? = nil,
        subtitleColor: Color = AthlyTheme.Color.text2
    ) {
        self.init(
            systemImage: systemImage,
            tint: tint,
            iconBackground: iconBackground,
            title: title,
            titleColor: titleColor,
            subtitle: subtitle,
            subtitleColor: subtitleColor,
            accessory: { EmptyView() }
        )
    }
}

/// Chevron de navegação das linhas tocáveis.
struct AthlyChevron: View {
    var body: some View {
        Image(systemName: "chevron.right")
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(AthlyTheme.Color.text3)
            .accessibilityHidden(true)
    }
}

/// Valor monoespaçado à direita da linha (versão do app, status de integração…).
struct AthlyRowValue: View {
    let text: String
    var color: Color = AthlyTheme.Color.text2

    var body: some View {
        Text(text)
            .font(AthlyTheme.Typography.mono(13))
            .foregroundStyle(color)
    }
}

/// Botão de largura total usado no rodapé das listas (sair da conta, vincular provedor).
struct AthlyWideButton<Label: View>: View {
    var background: AnyShapeStyle = AnyShapeStyle(AthlyTheme.Color.card)
    var border: Color = AthlyTheme.Color.borderMid
    var foreground: Color = AthlyTheme.Color.text1
    let action: () -> Void
    @ViewBuilder var label: () -> Label

    var body: some View {
        Button(action: action) {
            HStack(spacing: AthlyTheme.Space.s2) {
                label()
            }
            .font(AthlyTheme.Typography.semibold(16))
            .foregroundStyle(foreground)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(background)
            .clipShape(RoundedRectangle(cornerRadius: AthlyTheme.Radius.md, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AthlyTheme.Radius.md, style: .continuous)
                    .stroke(border, lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: AthlyTheme.Radius.md, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}
