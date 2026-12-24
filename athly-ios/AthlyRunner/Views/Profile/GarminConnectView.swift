import SwiftUI

/// Relógio Garmin (apps Connect IQ da Athly): parear com o código mostrado no relógio, ver o status
/// e desconectar. O app de treinos manda os treinos para Treino › Treinos no relógio; o campo de
/// dados devolve a corrida feita (rota e resultado de cada passo). Os dois usam o mesmo código.
struct GarminConnectView: View {
    @StateObject private var viewModel: GarminConnectViewModel
    @State private var deviceToUnpair: ConnectIqDevice?
    @Environment(\.dynamicTypeSize) private var typeSize
    @FocusState private var codeFocused: Bool

    init(viewModel: GarminConnectViewModel = GarminConnectViewModel()) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    private var connection: ConnectionStatus {
        if viewModel.isLoading { return .loading }
        if viewModel.devices.isEmpty && viewModel.loadFailed { return .failed }
        return .garmin(viewModel.devices)
    }

    var body: some View {
        IntegrationScreen {
            WatchHeader(brand: .garmin, status: connection)

            if !viewModel.devices.isEmpty {
                AthlySectionLabel("Seus relógios")
                devicesGroup
                AthlyListGroup {
                    IntegrationHelp("Adicionar outro relógio") { codeGroup }
                }
            } else if connection != .loading {
                Text("Leve seus treinos da Athly para o Garmin e receba suas corridas de volta.")
                    .font(AthlyTheme.Typography.body(14))
                    .foregroundStyle(AthlyTheme.Color.text2)
                    .multilineTextAlignment(.center)
                AthlySectionLabel("Código do relógio")
                codeGroup
            }

            if let error = viewModel.errorMessage {
                Text(error)
                    .font(AthlyTheme.Typography.body(14))
                    .foregroundStyle(AthlyTheme.Color.dangerInk)
                if viewModel.loadFailed {
                    Button("Tentar novamente") { Task { await viewModel.load() } }
                        .foregroundStyle(AthlyTheme.Color.primaryInk)
                }
            }

            AthlyListGroup {
                IntegrationHelp("Onde encontrar o código") { stepsGroup }
                AthlyRowDivider()
                IntegrationHelp("Como funciona") {
                    Text("Abra o app Athly no relógio com o Garmin Connect aberto no iPhone para sincronizar os próximos 7 dias. Corra com o app Athly para acompanhar o ritmo de cada tiro. Salve a corrida com o iPhone por perto e confirme a rota e os resultados na Athly.")
                }
                if hasDataField {
                    AthlyRowDivider()
                    IntegrationHelp("Campo de dados Athly") { fieldStepsGroup }
                }
            }
        }
        .navigationTitle("Garmin")
        .refreshable { await viewModel.load() }
        .task { await viewModel.load() }
        // Depois do código confirmado, acompanha até o relógio aparecer como ativo.
        .task(id: viewModel.hasPendingDevice) { await viewModel.watchPendingDevices() }
        .confirmationDialog(
            "Desconectar este relógio?",
            isPresented: Binding(
                get: { deviceToUnpair != nil },
                set: { if !$0 { deviceToUnpair = nil } }
            ),
            titleVisibility: .visible,
            presenting: deviceToUnpair
        ) { device in
            Button("Desconectar", role: .destructive) {
                Task { await viewModel.unpair(device) }
            }
        } message: { device in
            device.isDataField
                ? Text("O campo de dados deixa de enviar suas corridas para a Athly.")
                : Text("Os treinos da Athly saem do relógio na próxima vez que o app abrir nele.")
        }
    }

    // MARK: - Blocos

    private var devicesGroup: some View {
        AthlyListGroup {
            ForEach(Array(viewModel.devices.enumerated()), id: \.element.id) { index, device in
                if index > 0 {
                    AthlyRowDivider()
                }
                deviceRow(device)
            }
        }
    }

    private func deviceRow(_ device: ConnectIqDevice) -> some View {
        let status = statusLine(for: device)
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .trailing, spacing: 0))
            : AnyLayout(HStackLayout(spacing: 0))
        return layout {
            AthlyListRow(
                systemImage: device.isDataField ? "map.fill" : "stopwatch.fill",
                title: device.isDataField ? Text("Campo de dados Athly") : Text("Relógio Garmin"),
                subtitle: Text(status.text),
                subtitleColor: status.color
            )
            if viewModel.workingDeviceId == device.id {
                ProgressView()
                    .tint(AthlyTheme.Color.primary)
                    .scaleEffect(0.8)
            } else {
                Button {
                    deviceToUnpair = device
                } label: {
                    Text("Desconectar")
                        .font(AthlyTheme.Typography.semibold(13))
                        .foregroundStyle(AthlyTheme.Color.dangerInk)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .overlay(
                            Capsule().stroke(AthlyTheme.Color.danger.opacity(0.35), lineWidth: 1)
                        )
                }
                .frame(minHeight: 44)
                .buttonStyle(.plain)
                .disabled(viewModel.workingDeviceId != nil)
            }
        }
        .padding(.trailing, 12)
        .padding(.bottom, typeSize.isAccessibilitySize ? 12 : 0)
    }

    private var stepsGroup: some View {
        AthlyListGroup {
            AthlyListRow(
                systemImage: "1.circle.fill",
                title: Text("Instale o app Athly no relógio"),
                subtitle: Text("Pela Connect IQ Store, no celular")
            ) {
                if let storeURL = FeatureFlags.garminStoreURL {
                    Link(destination: storeURL) {
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(AthlyTheme.Color.text3)
                    }
                    .accessibilityLabel(Text("Abrir na Connect IQ Store"))
                }
            }
            AthlyRowDivider()
            AthlyListRow(
                systemImage: "2.circle.fill",
                title: Text("Abra o app no relógio"),
                subtitle: Text("Ele mostra um código de 8 dígitos")
            )
            AthlyRowDivider()
            AthlyListRow(
                systemImage: "3.circle.fill",
                title: Text("Digite o código na Athly")
            )
        }
    }

    private var hasDataField: Bool {
        viewModel.devices.contains { $0.isDataField }
    }

    private var fieldStepsGroup: some View {
        AthlyListGroup {
            AthlyListRow(
                systemImage: "1.circle.fill",
                title: Text("Instale o campo de dados Athly"),
                subtitle: Text("Pela Connect IQ Store, no celular")
            )
            AthlyRowDivider()
            AthlyListRow(
                systemImage: "2.circle.fill",
                title: Text("Adicione o campo a uma tela da corrida"),
                subtitle: Text("No relógio: Corrida › Configurações › Telas de dados")
            )
            AthlyRowDivider()
            AthlyListRow(
                systemImage: "3.circle.fill",
                title: Text("Abra a corrida no relógio"),
                subtitle: Text("Digite na Athly o código exibido no relógio")
            )
        }
    }

    private var codeGroup: some View {
        AthlyListGroup {
            TextField(
                "",
                text: Binding(get: { viewModel.code }, set: { viewModel.updateCode($0) }),
                prompt: Text(verbatim: "00000000").foregroundColor(AthlyTheme.Color.text3)
            )
            .font(AthlyTheme.Typography.mono(22))
            .kerning(4)
            .multilineTextAlignment(.center)
            .foregroundStyle(AthlyTheme.Color.text1)
            .keyboardType(.numberPad)
            .textContentType(.oneTimeCode)
            .focused($codeFocused)
            .padding(.vertical, 12)
            .padding(.horizontal, 13)
            .accessibilityLabel(Text("Código do relógio"))

            AthlyWideButton(
                background: AnyShapeStyle(AthlyTheme.Gradient.grad),
                border: .clear,
                foreground: .white,
                action: {
                    codeFocused = false
                    Task { await viewModel.claim() }
                }
            ) {
                if viewModel.isClaiming {
                    ProgressView().tint(.white).scaleEffect(0.8)
                } else {
                    Image(systemName: "link")
                        .font(.system(size: 13, weight: .semibold))
                    Text("Conectar relógio")
                }
            }
            .disabled(!viewModel.canClaim)
            .opacity(viewModel.canClaim || viewModel.isClaiming ? 1 : 0.55)
            .padding(.horizontal, 13)
            .padding(.bottom, 13)
        }
    }

    // MARK: - Derivados

    private func statusLine(for device: ConnectIqDevice) -> (text: String, color: Color) {
        guard device.isActive else {
            return (String(localized: "Aguardando o relógio…"), AthlyTheme.Color.warn)
        }
        if device.isDataField {
            guard let lastSeen = device.lastSeenDate else {
                return ("● " + String(localized: "Conectado · envia suas corridas"), AthlyTheme.Color.success)
            }
            let formatter = RelativeDateTimeFormatter()
            formatter.unitsStyle = .short
            let relative = formatter.localizedString(for: lastSeen, relativeTo: Date())
            return ("● " + String(localized: "Conectado · último contato \(relative)"), AthlyTheme.Color.success)
        }
        if device.lastSync?.storageFull == true {
            return (String(localized: "Memória de treinos cheia no relógio"), AthlyTheme.Color.warn)
        }
        if let failed = device.lastSync?.failed, failed > 0 {
            return (String(localized: "Alguns treinos não baixaram na última sincronização"), AthlyTheme.Color.warn)
        }
        guard let lastSync = device.lastSyncDate else {
            return ("● " + String(localized: "Conectado · ainda não sincronizou"), AthlyTheme.Color.success)
        }
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .short
        let relative = formatter.localizedString(for: lastSync, relativeTo: Date())
        return ("● " + String(localized: "Sincronizado \(relative)"), AthlyTheme.Color.success)
    }
}
