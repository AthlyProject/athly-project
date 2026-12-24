import SwiftUI

enum WatchBrand: String, CaseIterable {
    case garmin = "Garmin"
    case amazfit = "Amazfit"

    var provider: LocalizedStringKey {
        switch self {
        case .garmin: "Via Connect IQ"
        case .amazfit: "Via Zepp"
        }
    }

    static var available: [Self] {
        allCases.filter { $0 == .garmin ? FeatureFlags.garminWatchSync : FeatureFlags.zeppSync }
    }

    static var integrationNames: String {
        (available.map(\.rawValue) + ["Apple Health"]).joined(separator: " · ")
    }

    func logo(width: CGFloat) -> some View {
        Image(rawValue + "Logo")
            .resizable()
            .scaledToFit()
            .foregroundStyle(.white)
            .frame(width: width)
            .accessibilityHidden(true)
    }
}

enum ConnectionStatus: Equatable {
    case loading, disconnected, pending, connected, unavailable, failed

    static func garmin(_ devices: [ConnectIqDevice]) -> Self {
        if devices.isEmpty { return .disconnected }
        return devices.contains(where: \.isActive) ? .connected : .pending
    }

    static func amazfit(_ status: ZeppStatus) -> Self {
        guard status.enabled else { return .unavailable }
        return status.connected ? .connected : .disconnected
    }

    var title: LocalizedStringKey {
        switch self {
        case .loading: "Consultando conexão…"
        case .disconnected: "Não conectado"
        case .pending: "Aguardando o relógio…"
        case .connected: "Conectado"
        case .unavailable: "Temporariamente indisponível"
        case .failed: "Falha ao consultar conexão"
        }
    }

    private var color: Color {
        switch self {
        case .connected: AthlyTheme.Color.success
        case .pending, .unavailable, .failed: AthlyTheme.Color.warn
        default: AthlyTheme.Color.text2
        }
    }

    var label: some View {
        HStack(spacing: 6) {
            if self == .loading {
                ProgressView().controlSize(.small).accessibilityHidden(true)
            } else {
                Circle().fill(color).frame(width: 6, height: 6)
            }
            Text(title).font(AthlyTheme.Typography.semibold(13))
        }
        .foregroundStyle(color)
    }
}

struct IntegrationsShortcut: View {
    var body: some View {
        NavigationLink {
            IntegrationsView()
        } label: {
            HStack(spacing: 10) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) {
                        title.fixedSize()
                        Spacer(minLength: 0)
                        logos
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        title
                        logos
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                AthlyChevron()
            }
            .padding(14)
            .athlySurface()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Integrações"))
        .accessibilityValue(Text(WatchBrand.integrationNames))
    }

    private var title: some View {
        Text("Integrações")
            .font(AthlyTheme.Typography.semibold(15))
            .foregroundStyle(AthlyTheme.Color.text1)
    }

    private var logos: some View {
        HStack(spacing: 12) {
            ForEach(WatchBrand.available, id: \.self) { $0.logo(width: 58) }
            Image(systemName: "heart.fill").foregroundStyle(AthlyTheme.Color.text1)
                .font(.system(size: 16))
        }
    }
}

struct IntegrationsView: View {
    var body: some View {
        IntegrationScreen {
            if !WatchBrand.available.isEmpty {
                AthlySectionLabel("Relógios")
                ForEach(WatchBrand.available, id: \.self) { brand in
                    WatchLink(brand: brand)
                }
            }
            AthlySectionLabel("Saúde")
            NavigationLink {
                HealthKitRunsView(showsPlanTab: false)
            } label: {
                AthlyListRow(systemImage: "heart.fill",
                             title: Text("Apple Health"), subtitle: Text("Importar corridas do Apple Health")) {
                    AthlyChevron()
                }
                .athlySurface()
            }
            .buttonStyle(.plain)
        }
        .navigationTitle("Integrações")
    }
}

private struct WatchLink: View {
    let brand: WatchBrand
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var status = ConnectionStatus.loading

    private var layout: AnyLayout {
        typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(spacing: 14))
    }

    var body: some View {
        NavigationLink {
            switch brand {
            case .garmin: GarminConnectView()
            case .amazfit: ZeppConnectView()
            }
        } label: {
            HStack(spacing: 14) {
                layout {
                    brand.logo(width: 80)
                        .frame(width: 100, height: 52)
                        .background(AthlyTheme.Color.bgAlt, in: RoundedRectangle(cornerRadius: AthlyTheme.Radius.sm, style: .continuous))
                    VStack(alignment: .leading, spacing: 5) {
                        Text(brand.rawValue)
                            .font(AthlyTheme.Typography.semibold(16))
                        Text(brand.provider)
                            .font(AthlyTheme.Typography.body(13))
                            .foregroundStyle(AthlyTheme.Color.text2)
                        status.label
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                AthlyChevron()
            }
            .padding(14)
            .athlySurface()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .task {
            do {
                let updated: ConnectionStatus
                switch brand {
                case .garmin: updated = .garmin(try await APIClient.shared.listConnectIqDevices())
                case .amazfit: updated = .amazfit(try await APIClient.shared.zeppStatus())
                }
                if !Task.isCancelled { status = updated }
            } catch {
                if !Task.isCancelled { status = .failed }
            }
        }
    }
}

struct IntegrationScreen<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        ScrollView {
            VStack(spacing: 12) { content() }
                .padding(AthlyTheme.Space.s4)
        }
        .foregroundStyle(AthlyTheme.Color.text1)
        .scrollDismissesKeyboard(.interactively)
        .athlyTabBarContentClearance()
        .background {
            RadialGradient(colors: [AthlyTheme.Color.primarySoft, .clear],
                           center: .topLeading, startRadius: 0, endRadius: 300)
                .background(AthlyTheme.Color.bg)
                .ignoresSafeArea()
        }
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct WatchHeader: View {
    let brand: WatchBrand
    let status: ConnectionStatus

    var body: some View {
        VStack(spacing: 16) {
            brand.logo(width: 140)
            status.label
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(AthlyTheme.Color.card, in: Capsule())
        }
        .padding(.vertical, 24)
        .frame(maxWidth: .infinity)
        .athlySurface()
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(brand.rawValue))
        .accessibilityValue(Text(status.title))
    }
}

struct IntegrationHelp<Content: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder var content: () -> Content

    init(_ title: LocalizedStringKey, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.content = content
    }

    var body: some View {
        DisclosureGroup {
            content()
                .font(AthlyTheme.Typography.body(14))
                .foregroundStyle(AthlyTheme.Color.text2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 10)
        } label: {
            Text(title).font(AthlyTheme.Typography.semibold(14))
        }
        .tint(AthlyTheme.Color.text3)
        .padding(14)
    }
}
