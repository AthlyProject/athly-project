import SwiftUI

struct StatusBadgeView: View {
    let status: WorkoutStatus

    private var label: String {
        switch status {
        case .done: return String(localized: "Concluído")
        case .scheduled: return String(localized: "Agendado")
        case .partial: return String(localized: "Parcial")
        case .skipped: return String(localized: "Pulado")
        }
    }

    private var color: Color {
        switch status {
        case .done: return AthlyTheme.Color.success
        case .scheduled: return AthlyTheme.Color.primary
        case .partial: return AthlyTheme.Color.warn
        case .skipped: return AthlyTheme.Color.dangerInk
        }
    }

    /// Landing `.badge`: JetBrains Mono 600 12, 28 pt pill, soft tint + 25% border in the status color.
    var body: some View {
        Text(label)
            .font(.custom("JetBrainsMono-SemiBold", size: 12))
            .textCase(.uppercase)
            .tracking(0.6)
            .lineLimit(1)
            .padding(.horizontal, AthlyTheme.Space.s3)
            .frame(minHeight: 28)
            .background(color.opacity(0.12))
            .foregroundStyle(color)
            .clipShape(Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(color.opacity(0.25), lineWidth: 1)
            )
    }
}
