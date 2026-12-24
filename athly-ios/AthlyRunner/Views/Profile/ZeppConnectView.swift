import SwiftUI

struct ZeppConnectView: View {
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var model = ZeppConnectViewModel()
    @State private var confirmingDisconnect = false

    var body: some View {
        IntegrationScreen {
            WatchHeader(brand: .amazfit, status: model.connection)

            if model.connection == .disconnected {
                info("Conecte sua conta Zepp para trazer as corridas do Amazfit para a Athly.")
                primaryButton("Conectar ao Zepp", icon: "link", action: .authorize) {
                    if let url = await model.authorize() {
                        openURL(url) { accepted in
                            if !accepted { model.authorizationFailed() }
                        }
                    }
                }
            } else if model.canSend {
                workouts
            }

            if let error = model.error ?? (model.canSend ? model.status?.error : nil) {
                Text(error)
                    .font(AthlyTheme.Typography.body(14))
                    .foregroundStyle(AthlyTheme.Color.dangerInk)
            }

            if model.status?.enabled == true {
                AthlyListGroup {
                    IntegrationHelp("Como sincronizar corridas") {
                        Text("Após correr, sincronize o relógio no Zepp. Na Athly, vincule a corrida a um treino, salve como corrida livre ou ignore. Para escolher outra corrida, abra o treino e toque em Concluir treino ou Adicionar dados.")
                    }
                    if model.status?.workoutsEnabled == true {
                        AthlyRowDivider()
                        IntegrationHelp("Como enviar treinos") {
                            Text("O envio substitui os treinos de hoje e dos próximos seis dias. Se não houver treinos, o Zepp limpa esse período. Depois, abra o Zepp e sincronize o relógio.")
                        }
                    }
                }
            }

            Button {
                Task { await model.refresh() }
            } label: {
                HStack {
                    if model.refreshing { ProgressView().controlSize(.small) }
                    Label("Atualizar conexão", systemImage: "arrow.clockwise")
                }
                .frame(minHeight: 44)
            }
            .font(AthlyTheme.Typography.semibold(14))
            .foregroundStyle(AthlyTheme.Color.primaryInk)
            .disabled(model.busy)

            if model.connection == .connected {
                Button(role: .destructive) {
                    confirmingDisconnect = true
                } label: {
                    HStack {
                        if model.action == .disconnect { ProgressView() }
                        Text("Desconectar")
                    }
                    .frame(minHeight: 44)
                }
                .foregroundStyle(AthlyTheme.Color.dangerInk)
                .font(AthlyTheme.Typography.semibold(14))
                .disabled(model.busy)
            }
        }
        .navigationTitle("Amazfit")
        .task { await model.refresh() }
        .refreshable { await model.refresh() }
        .onChange(of: scenePhase) { phase in
            if phase == .active { Task { await model.refresh() } }
        }
        .confirmationDialog("Desconectar do Zepp?", isPresented: $confirmingDisconnect, titleVisibility: .visible) {
            Button("Desconectar", role: .destructive) { Task { await model.disconnect() } }
        }
    }

    private var workouts: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Treinos planejados", systemImage: "calendar")
                .font(AthlyTheme.Typography.semibold(17))
            info("Próximos 7 dias")
            if let date = model.status?.lastSyncAt {
                Text("Último envio confirmado: \(formattedSyncDate(date))")
                    .font(AthlyTheme.Typography.body(13))
                    .foregroundStyle(AthlyTheme.Color.text2)
            }
            primaryButton("Enviar treinos ao Zepp", icon: "arrow.up.circle", action: .sync) {
                await model.send()
            }
            if let count = model.sentCount {
                VStack(alignment: .leading, spacing: 5) {
                    if count == 0 {
                        Text("Sem treinos agendados. O Zepp removeu os treinos enviados para esse período.")
                    } else {
                        Text("Treinos aceitos pelo Zepp: \(count)")
                    }
                    Text("Abra o Zepp e sincronize o relógio.")
                }
                .font(AthlyTheme.Typography.body(14))
                .foregroundStyle(AthlyTheme.Color.success)
            }
        }
        .padding(16)
        .athlySurface()
    }

    private func info(_ key: LocalizedStringKey) -> some View {
        Text(key)
            .font(AthlyTheme.Typography.body(14))
            .foregroundStyle(AthlyTheme.Color.text2)
    }

    private func primaryButton(_ title: LocalizedStringKey, icon: String,
                               action: ZeppConnectViewModel.Action,
                               perform: @escaping @MainActor () async -> Void) -> some View {
        Button {
            Task { await perform() }
        } label: {
            HStack(spacing: AthlyTheme.Space.s2) {
                if model.action == action { ProgressView().tint(AthlyTheme.Color.onGrad) }
                else { Image(systemName: icon) }
                Text(title)
            }
        }
        .buttonStyle(AthlyPrimaryButtonStyle())
        .disabled(model.busy)
        .opacity(model.busy && model.action != action ? 0.6 : 1)
    }

    private func formattedSyncDate(_ value: String) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let date = formatter.date(from: value) ?? ISO8601DateFormatter().date(from: value)
        return date?.formatted(date: .abbreviated, time: .shortened) ?? value
    }
}
