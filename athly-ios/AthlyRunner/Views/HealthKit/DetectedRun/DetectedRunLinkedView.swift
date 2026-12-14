import SwiftUI

/// S3 · Confirmação do vínculo, comparando o planejado com o que foi realizado.
struct DetectedRunLinkedView: View {
    let run: HealthKitRunItem
    let workout: WorkoutModel?
    var isFromGarmin = false
    var heartRateSuggestion: WorkoutHeartRateSuggestion?
    let onOpenPlan: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 0) {
                    successHero
                    if let workout {
                        comparisonCard(workout)
                            .padding(.horizontal, AthlyTheme.Space.s4)
                            .padding(.top, AthlyTheme.Space.s6)
                    }
                    if let suggestion = heartRateSuggestion {
                        WorkoutHeartRateSuggestionCard(suggestion: suggestion)
                            .padding(.horizontal, AthlyTheme.Space.s4)
                            .padding(.top, AthlyTheme.Space.s3)
                    }
                }
                .padding(.bottom, AthlyTheme.Space.s4)
            }
            .scrollContentBackground(.hidden)

            footer
        }
    }

    // MARK: - Hero

    private var successHero: some View {
        VStack(spacing: 0) {
            ZStack {
                Circle()
                    .fill(AthlyTheme.Color.success.opacity(0.10))
                Circle()
                    .stroke(AthlyTheme.Color.success.opacity(0.22), lineWidth: 1)
                Image(systemName: "checkmark")
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(AthlyTheme.Color.success)
            }
            .frame(width: 72, height: 72)
            .accessibilityHidden(true)

            Text("Treino vinculado!")
                .font(AthlyTheme.Typography.heading(22))
                .foregroundStyle(AthlyTheme.Color.text1)
                .padding(.top, AthlyTheme.Space.s4)
                .accessibilityAddTraits(.isHeader)

            if let workout {
                // Dois Text (e não um ternário de String) para as duas frases continuarem traduzíveis.
                (isFromGarmin
                    ? Text("Sua corrida do Garmin foi atribuída ao treino \(workout.title).")
                    : Text("Sua corrida do Apple Saúde foi atribuída ao treino \(workout.title)."))
                    .font(AthlyTheme.Typography.body(15))
                    .foregroundStyle(AthlyTheme.Color.text2)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 300)
                    .padding(.top, AthlyTheme.Space.s2)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, AthlyTheme.Space.s4)
        .padding(.top, AthlyTheme.Space.s6)
    }

    // MARK: - Planejado × realizado

    private func comparisonCard(_ workout: WorkoutModel) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(workout.title)
                .font(AthlyTheme.Typography.semibold(16))
                .foregroundStyle(AthlyTheme.Color.text1)

            Text(linkedMeta(workout))
                .font(AthlyTheme.Typography.body(13))
                .foregroundStyle(AthlyTheme.Color.text2)
                .padding(.top, 2)

            HStack(alignment: .top, spacing: AthlyTheme.Space.s2) {
                comparisonColumn(
                    title: "Planejado",
                    isActual: false,
                    rows: plannedRows(workout)
                )
                comparisonColumn(
                    title: "Realizado",
                    isActual: true,
                    rows: actualRows()
                )
            }
            .padding(.top, AthlyTheme.Space.s4)

            if let verdict = verdictText(workout) {
                let tint = verdict.met ? AthlyTheme.Color.success : AthlyTheme.Color.warn
                HStack(alignment: .firstTextBaseline, spacing: AthlyTheme.Space.s2) {
                    Image(systemName: verdict.met ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .accessibilityHidden(true)
                    Text(verdict.text)
                        .font(AthlyTheme.Typography.semibold(13))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(tint)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, AthlyTheme.Space.s3)
                .padding(.vertical, AthlyTheme.Space.s3)
                .background(tint.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: AthlyTheme.Radius.sm, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: AthlyTheme.Radius.sm, style: .continuous)
                        .stroke(tint.opacity(0.25), lineWidth: 1)
                )
                .padding(.top, AthlyTheme.Space.s3)
            }
        }
        .padding(AthlyTheme.Space.s4)
        .athlyCard()
    }

    private func comparisonColumn(
        title: LocalizedStringKey,
        isActual: Bool,
        rows: [(LocalizedStringKey, String)]
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .athlyLabelStyle(color: isActual ? AthlyTheme.Color.primary : AthlyTheme.Color.text3)
                .padding(.bottom, AthlyTheme.Space.s2)

            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(alignment: .firstTextBaseline) {
                    Text(row.0)
                        .font(AthlyTheme.Typography.body(13))
                        .foregroundStyle(AthlyTheme.Color.text2)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Spacer(minLength: AthlyTheme.Space.s1)
                    Text(row.1)
                        .font(AthlyTheme.Typography.mono(14))
                        .foregroundStyle(AthlyTheme.Color.text1)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .padding(.vertical, AthlyTheme.Space.s1)
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AthlyTheme.Space.s3)
        .background(isActual ? AthlyTheme.Color.primarySoft : Color.clear)
        .clipShape(RoundedRectangle(cornerRadius: AthlyTheme.Radius.sm, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AthlyTheme.Radius.sm, style: .continuous)
                .stroke(
                    isActual ? AthlyTheme.Color.primaryB : AthlyTheme.Color.border,
                    lineWidth: 1
                )
        )
    }

    private func plannedRows(_ workout: WorkoutModel) -> [(LocalizedStringKey, String)] {
        var rows: [(LocalizedStringKey, String)] = []
        if let km = workout.totalDistanceKm {
            rows.append(("Distância", "\(LocalizedFormatting.formattedDistanceKm(km)) km"))
        }
        if let minutes = workout.totalDurationMinutes {
            rows.append(("Duração", formattedPlannedDuration(minutes: minutes)))
        }
        if rows.isEmpty {
            rows.append(("Prescrição", String(localized: "livre")))
        }
        return rows
    }

    /// Duração planejada no mesmo formato do realizado: "50:00", ou "1:05:00" acima de uma hora.
    private func formattedPlannedDuration(minutes: Int) -> String {
        if minutes >= 60 {
            return String(format: "%d:%02d:00", minutes / 60, minutes % 60)
        }
        return String(format: "%02d:00", minutes)
    }

    private func actualRows() -> [(LocalizedStringKey, String)] {
        [
            ("Distância", "\(run.formattedDistance) km"),
            ("Pace real", run.formattedPace),
            ("Duração", run.formattedDuration)
        ]
    }

    /// Só afirma "meta cumprida" quando há distância planejada para comparar.
    /// `met` decide a cor: verde só quando a meta foi cumprida, âmbar quando ficou abaixo.
    private func verdictText(_ workout: WorkoutModel) -> (text: String, met: Bool)? {
        guard let plannedKm = workout.totalDistanceKm, plannedKm > 0 else { return nil }
        let actualKm = run.distanceKm
        let delta = (actualKm - plannedKm) / plannedKm * 100
        let rounded = abs(delta).rounded()
        if delta >= -5 {
            if rounded < 1 {
                return (String(localized: "Meta cumprida — distância planejada atingida."), true)
            }
            return delta >= 0
                ? (String(localized: "Meta cumprida — \(Int(rounded))% acima da distância planejada."), true)
                : (String(localized: "Meta cumprida — \(Int(rounded))% abaixo da distância planejada."), true)
        }
        return (String(localized: "\(Int(rounded))% abaixo da distância planejada."), false)
    }

    private func linkedMeta(_ workout: WorkoutModel) -> String {
        let df = DateFormatter()
        df.locale = .current
        df.setLocalizedDateFormatFromTemplate("EEEEdMMM")
        return "\(df.string(from: workout.parsedDate).capitalized) · \(String(localized: "vinculado ao plano"))"
    }

    // MARK: - Footer

    private var footer: some View {
        VStack(spacing: AthlyTheme.Space.s1) {
            Button("Ver treino no plano") { onOpenPlan() }
                .buttonStyle(AthlyGradientButtonStyle())

            Button {
                onDismiss()
            } label: {
                Text("Voltar ao início")
                    .font(AthlyTheme.Typography.semibold(15))
                    .foregroundStyle(AthlyTheme.Color.text2)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, AthlyTheme.Space.s4)
        .padding(.top, AthlyTheme.Space.s3)
        .padding(.bottom, AthlyTheme.Space.s2)
        .overlay(alignment: .top) {
            Rectangle().fill(AthlyTheme.Color.border).frame(height: 1)
        }
    }
}
