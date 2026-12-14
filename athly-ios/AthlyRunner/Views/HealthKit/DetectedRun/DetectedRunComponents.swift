import SwiftUI

// Blocos compartilhados pelas três telas do fluxo de detecção.
// O `statCell` existe para não abrir uma quinta cópia da mesma célula de métrica
// (WorkoutDetailView, WorkoutCompletionSheet, TrainingPlanDetailView, DashboardView).

/// Célula de métrica: valor monoespaçado com o rótulo embaixo (como `RunHeadlineMetrics`).
struct DetectedRunStatCell: View {
    let value: String
    let unit: String?
    let key: LocalizedStringKey

    init(value: String, unit: String? = nil, key: LocalizedStringKey) {
        self.value = value
        self.unit = unit
        self.key = key
    }

    var body: some View {
        VStack(spacing: AthlyTheme.Space.s1) {
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(value)
                    .font(AthlyTheme.Typography.mono(17))
                    .foregroundStyle(AthlyTheme.Color.text1)
                if let unit {
                    Text(unit)
                        .font(AthlyTheme.Typography.mono(12))
                        .foregroundStyle(AthlyTheme.Color.text3)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)

            Text(key)
                .font(AthlyTheme.Typography.body(12))
                .foregroundStyle(AthlyTheme.Color.text3)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, AthlyTheme.Space.s3)
        .padding(.horizontal, AthlyTheme.Space.s1)
        .accessibilityElement(children: .combine)
    }
}

/// Faixa horizontal de métricas com divisores, dentro de um card.
struct DetectedRunStatsRow<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: 0) {
            content
        }
        .athlyCard()
    }
}

struct DetectedRunStatDivider: View {
    var body: some View {
        Rectangle()
            .fill(AthlyTheme.Color.border)
            .frame(width: 1, height: 40)
    }
}

/// Card de opção da pergunta "estava no plano?". `isSelectable` mostra o círculo de check;
/// caso contrário mostra o chevron de navegação (abre o calendário).
struct DetectedRunOptionCard: View {
    let systemImage: String
    let iconTint: Color
    let title: LocalizedStringKey
    let subtitle: LocalizedStringKey
    let isSelected: Bool
    let showsChevron: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: AthlyTheme.Space.s3) {
                Image(systemName: systemImage)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(iconTint)
                    .frame(width: 40, height: 40)
                    .background(AthlyTheme.Color.card2)
                    .clipShape(RoundedRectangle(cornerRadius: AthlyTheme.Radius.sm, style: .continuous))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(AthlyTheme.Typography.semibold(16))
                        .foregroundStyle(AthlyTheme.Color.text1)
                    Text(subtitle)
                        .font(AthlyTheme.Typography.body(13))
                        .foregroundStyle(AthlyTheme.Color.text2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if showsChevron {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(isSelected ? AthlyTheme.Color.primary : AthlyTheme.Color.text3)
                        .accessibilityHidden(true)
                } else {
                    DetectedRunCheckCircle(isSelected: isSelected, size: 22)
                }
            }
            .padding(AthlyTheme.Space.s3)
            .background(isSelected ? AthlyTheme.Color.primarySoft : AthlyTheme.Color.surface)
            .clipShape(RoundedRectangle(cornerRadius: AthlyTheme.Radius.md, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AthlyTheme.Radius.md, style: .continuous)
                    .stroke(isSelected ? AthlyTheme.Color.primary : AthlyTheme.Color.borderMid, lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: AthlyTheme.Radius.md, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Círculo de seleção: vazio quando não selecionado, preenchido com um check branco quando sim.
struct DetectedRunCheckCircle: View {
    let isSelected: Bool
    var size: CGFloat = 20

    var body: some View {
        ZStack {
            Circle()
                .fill(isSelected ? AthlyTheme.Color.primary : Color.clear)
            Circle()
                .stroke(isSelected ? AthlyTheme.Color.primary : AthlyTheme.Color.borderMid, lineWidth: 1.5)
            if isSelected {
                Image(systemName: "checkmark")
                    .font(.system(size: size * 0.5, weight: .bold))
                    .foregroundStyle(Color.white)
            }
        }
        .frame(width: size, height: size)
        .animation(AthlyTheme.Motion.easeOut(AthlyTheme.Motion.dFast), value: isSelected)
        .accessibilityHidden(true)
    }
}
