import SwiftUI

// MARK: - AppTab

enum AppTab: String, CaseIterable {
    case dashboard
    case plan
    case run
    case history
    case profile

    var title: LocalizedStringKey {
        switch self {
        case .dashboard: return "Home"
        case .plan:      return "Plan"
        case .run:       return "Run"
        case .history:   return "History"
        case .profile:   return "Profile"
        }
    }

    var icon: String {
        switch self {
        case .dashboard: return "house.fill"
        case .plan:      return "calendar"
        case .run:       return "figure.run"
        case .history:   return "clock.fill"
        case .profile:   return "person.fill"
        }
    }
}

// MARK: - FloatingTabBar

struct FloatingTabBar: View {
    @Binding var selectedTab: AppTab

    var body: some View {
        HStack(spacing: 3) {
            ForEach(AppTab.allCases, id: \.self) { tab in
                let isActive = selectedTab == tab
                Button {
                    PerformanceTrace.signposter.emitEvent("TabSelected")
                    selectedTab = tab
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: tab.icon)
                            .font(.system(size: tab == .run ? 20 : 17))
                            .foregroundStyle(isActive ? AthlyTheme.Color.primary : AthlyTheme.Color.text3)

                        Text(tab.title)
                            .font(AthlyTheme.Typography.semibold(11))
                            .foregroundStyle(isActive ? AthlyTheme.Color.primary : AthlyTheme.Color.text3)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .padding(.horizontal, 4)
                    .background(
                        isActive
                            ? AthlyTheme.Color.primarySoft
                            : Color.clear
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .animation(AthlyTheme.Motion.easeOut(AthlyTheme.Motion.dFast), value: isActive)
                }
                .accessibilityAddTraits(isActive ? .isSelected : [])
                .accessibilityIdentifier("tab.\(tab)")
            }
        }
        .padding(7)
        .background(
            ZStack {
                AthlyTheme.Color.bgAlt.opacity(0.95)
            }
        )
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: AthlyTheme.Radius.lg, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AthlyTheme.Radius.lg, style: .continuous)
                .stroke(AthlyTheme.Color.borderMid, lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.35), radius: 14, y: 5)
        .padding(.horizontal, 16)
    }
}
