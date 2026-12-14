import SwiftUI

/// Card que mostra o insight/meta gerado pela IA para a semana atual (metrics.fitnessInsights / trend).
struct WeeklyGoalInsightCard: View {
    let goal: WeeklyGoalResponse
    var weekNumber: Int? = nil

    var body: some View {
        guard let metrics = goal.metrics,
              let insights = metrics.fitnessInsights, !insights.isEmpty else {
            return AnyView(EmptyView())
        }

        return AnyView(
            VStack(alignment: .leading, spacing: 10) {
                Text(weekChipLabel)
                    .font(AthlyTheme.Typography.body(12))
                    .foregroundStyle(AthlyTheme.Color.text3)

                HStack(spacing: 6) {
                    Image(systemName: "plus.circle")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(AthlyTheme.Color.violetText)
                        .accessibilityHidden(true)
                    Text("Meta da Semana")
                        .font(AthlyTheme.Typography.semibold(15))
                        .foregroundStyle(AthlyTheme.Color.text1)
                    Spacer()
                    if let trend = metrics.trend, !trend.isEmpty {
                        trendBadge(trend)
                    }
                }

                Text(insights)
                    .font(AthlyTheme.Typography.body(14))
                    .foregroundStyle(AthlyTheme.Color.text2)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineLimit(4)

                if let pace = metrics.avgPace, let dist = metrics.totalDistanceKm {
                    HStack(spacing: 0) {
                        metricChip(label: "Vol. alvo", value: String(format: "%.1f km", dist))
                        Rectangle()
                            .fill(AthlyTheme.Color.borderMid)
                            .frame(width: 1, height: 28)
                        metricChip(label: "Pace ref.", value: pace)
                        if let runs = metrics.runsAnalyzed {
                            Rectangle()
                                .fill(AthlyTheme.Color.borderMid)
                                .frame(width: 1, height: 28)
                            metricChip(label: "Corridas anal.", value: "\(runs)")
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(AthlyTheme.Color.borderMid, lineWidth: 1)
                    )
                }
            }
            .padding(AthlyTheme.Space.s4)
            .athlyInsightCard()
        )
    }

    private var weekChipLabel: String {
        let start = goal.parsedStartDate
        let end = goal.parsedEndDate
        let cal = Calendar.current

        let sameMonth = cal.component(.month, from: start) == cal.component(.month, from: end) &&
                        cal.component(.year, from: start) == cal.component(.year, from: end)

        let startDay = cal.component(.day, from: start)
        let endDay = cal.component(.day, from: end)

        let monthYearFmt = DateFormatter()
        monthYearFmt.locale = Locale.autoupdatingCurrent

        let dateRange: String
        if sameMonth {
            monthYearFmt.dateFormat = "MMM yyyy"
            dateRange = "\(startDay)–\(endDay) \(monthYearFmt.string(from: end))"
        } else {
            let startFmt = DateFormatter()
            startFmt.locale = Locale.autoupdatingCurrent
            startFmt.dateFormat = "d MMM"
            monthYearFmt.dateFormat = "d MMM yyyy"
            dateRange = "\(startFmt.string(from: start)) – \(monthYearFmt.string(from: end))"
        }

        if let n = weekNumber {
            return String(localized: "Semana \(n) · \(dateRange)")
        }
        return dateRange
    }

    private func trendBadge(_ trend: String) -> some View {
        let (label, color) = trendInfo(trend)
        return Text(label)
            .font(AthlyTheme.Typography.semibold(11))
            .foregroundStyle(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(color.opacity(0.15))
            .clipShape(Capsule())
    }

    private func trendInfo(_ trend: String) -> (String, Color) {
        switch trend.lowercased() {
        case let t where t.contains("improving"):
            return (String(localized: "Em alta"), AthlyTheme.Color.success)
        case "maintaining":
            return (String(localized: "Estável"), AthlyTheme.Color.primary)
        case "declining":
            return (String(localized: "Em baixa"), AthlyTheme.Color.warn)
        default:
            return (trend, AthlyTheme.Color.text2)
        }
    }

    private func metricChip(label: LocalizedStringKey, value: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(AthlyTheme.Typography.mono(15))
                .foregroundStyle(AthlyTheme.Color.text1)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(label)
                .font(AthlyTheme.Typography.body(12))
                .foregroundStyle(AthlyTheme.Color.text3)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }
}
