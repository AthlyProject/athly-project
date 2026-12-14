import SwiftUI

struct GeneralProgressCard: View {
    let streak: Int
    let achievements: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            header
            metricsRow

            Rectangle()
                .fill(AthlyTheme.Color.borderMid)
                .frame(height: 1)

            consistencySection
        }
        .padding(AthlyTheme.Space.s4)
        .athlyCard()
    }

    private var header: some View {
        Text("Sua evolução acumulada")
            .font(AthlyTheme.Typography.semibold(17))
            .foregroundStyle(AthlyTheme.Color.text1)
            .accessibilityAddTraits(.isHeader)
    }

    private var metricsRow: some View {
        HStack(spacing: 16) {
            metricSummary(
                icon: "flame.fill",
                value: "\(streak)",
                label: streak == 1 ? String(localized: "treino em sequência") : String(localized: "treinos em sequência"),
                tint: AthlyTheme.Color.warn
            )

            Rectangle()
                .fill(AthlyTheme.Color.borderMid)
                .frame(width: 1, height: 44)

            metricSummary(
                icon: "trophy.fill",
                value: "\(achievements)",
                label: achievements == 1 ? String(localized: "conquista") : String(localized: "conquistas"),
                tint: AthlyTheme.Color.text2
            )
        }
    }

    private func metricSummary(icon: String, value: String, label: String, tint: Color) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 26)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(value)
                    .font(AthlyTheme.Typography.mono(24))
                    .foregroundStyle(AthlyTheme.Color.text1)
                Text(label)
                    .font(AthlyTheme.Typography.body(13))
                    .foregroundStyle(AthlyTheme.Color.text3)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var consistencySection: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "checkmark.shield.fill")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(AthlyTheme.Color.text2)
                .frame(width: 36, height: 36)
                .background(AthlyTheme.Color.card2)
                .clipShape(Circle())
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: AthlyTheme.Space.s1) {
                Text("Progresso sem pressa")
                    .font(AthlyTheme.Typography.semibold(16))
                    .foregroundStyle(AthlyTheme.Color.text1)
                Text("Base forte vem de repetir bons treinos, respeitar os dias leves e chegar inteiro nos treinos-chave.")
                    .font(AthlyTheme.Typography.body(13))
                    .foregroundStyle(AthlyTheme.Color.text2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
    }
}
