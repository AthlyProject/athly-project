import SwiftUI

struct SportBadgeView: View {
    let sport: SportType

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: sport.sfSymbol)
                .font(.system(size: 12, weight: .semibold))
                .accessibilityHidden(true)

            Text(sport.label)
                .font(AthlyTheme.Typography.medium(13))
        }
        .padding(.horizontal, AthlyTheme.Space.s3)
        .frame(height: 28)
        .background(AthlyTheme.Color.card)
        .foregroundStyle(AthlyTheme.Color.text2)
        .clipShape(Capsule())
        .overlay(
            Capsule()
                .stroke(AthlyTheme.Color.borderMid, lineWidth: 1)
        )
    }
}
