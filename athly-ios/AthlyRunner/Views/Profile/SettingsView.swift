import SwiftUI
import RevenueCatUI

/// Ajustes do app (design v2): lembretes, assinatura, integrações, admin, sobre e o acesso
/// à tela de conta. Tudo que era configuração dentro do perfil mora aqui.
struct SettingsView: View {
    let userProfile: UserProfile?

    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var planVM: TrainingPlanViewModel
    @EnvironmentObject var entitlementManager: EntitlementManager

    @State private var profile: UserProfile?
    @State private var remindersEnabled = true
    @State private var showCustomerCenter = false
    @State private var showPaywall = false
    @State private var showLogoutConfirmation = false
    @State private var isUpdatingBiometricLogin = false
    @State private var biometricLoginError: String?
    /// Relógios Garmin pareados; nil enquanto carrega (ou sem rede).
    @State private var garminDevices: [ConnectIqDevice]?

    private static let adminEmails: Set<String> = [
        "alexandrefonseca998@gmail.com",
    ]

    init(userProfile: UserProfile?) {
        self.userProfile = userProfile
        _profile = State(initialValue: userProfile)
    }

    private var isAdminUser: Bool {
        guard let email = profile?.email else { return false }
        return Self.adminEmails.contains(email.lowercased())
    }

    var body: some View {
        ZStack {
            AthlyTheme.Color.bg
                .ignoresSafeArea()

            RadialGradient(
                colors: [AthlyTheme.Color.primary.opacity(0.12), .clear],
                center: .init(x: 0.0, y: 0.0),
                startRadius: 0, endRadius: 220
            )
            .ignoresSafeArea()

            ScrollView {
                VStack(spacing: AthlyTheme.Space.s2) {
                    AthlySectionLabel("Lembretes")
                    remindersGroup

                    AthlySectionLabel("Assinatura")
                    subscriptionCard

                    AthlySectionLabel("Integrações")
                    integrationsGroup

                    if isAdminUser {
                        AthlySectionLabel("Admin")
                        adminGroup
                    }

                    AthlySectionLabel("Sobre")
                    aboutGroup

                    AthlySectionLabel("Conta")
                    accountGroup

                    logoutButton
                        .padding(.top, AthlyTheme.Space.s5)
                }
                .padding(.horizontal, AthlyTheme.Space.s4)
                .padding(.bottom, AthlyTheme.Space.s4)
            }
            .scrollContentBackground(.hidden)
            .athlyTabBarContentClearance()
        }
        .navigationTitle("Ajustes")
        .navigationBarTitleDisplayMode(.inline)
        .task { await loadProfileIfNeeded() }
        .task { await authViewModel.refreshBiometricLoginState() }
        .onAppear {
            remindersEnabled = NotificationService.shared.isEnabled
            // onAppear (e não .task): atualiza o status ao voltar da tela do relógio.
            if FeatureFlags.garminWatchSync {
                Task { garminDevices = try? await APIClient.shared.listConnectIqDevices() }
            }
        }
        .sheet(isPresented: $showCustomerCenter) {
            CustomerCenterView()
        }
        .sheet(isPresented: $showPaywall) {
            AthlyPaywallView(mode: .dismissible)
                .environmentObject(entitlementManager)
                .environmentObject(authViewModel)
        }
        .confirmationDialog("Sair da conta", isPresented: $showLogoutConfirmation, titleVisibility: .hidden) {
            Button("Sair da conta", role: .destructive) {
                Task { await authViewModel.logout() }
            }
            Button("Cancelar", role: .cancel) {}
        }
        .alert(
            Text(authViewModel.biometryKind.displayName),
            isPresented: Binding(get: { biometricLoginError != nil }, set: { if !$0 { biometricLoginError = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(biometricLoginError ?? "")
        }
    }

    // MARK: - Lembretes

    private var remindersGroup: some View {
        AthlyListGroup {
            AthlyListRow(
                systemImage: "bell.badge",
                title: Text("Lembretes de treino"),
                subtitle: Text("Notificação no dia do treino agendado")
            ) {
                Toggle("Lembretes de treino", isOn: $remindersEnabled)
                    .labelsHidden()
                    .tint(AthlyTheme.Color.primary)
                    .onChange(of: remindersEnabled) { newValue in
                        Task { await NotificationService.shared.setEnabled(newValue, workouts: planVM.allWorkouts) }
                    }
            }
        }
    }

    // MARK: - Assinatura

    private var subscriptionCard: some View {
        VStack(alignment: .leading, spacing: AthlyTheme.Space.s3) {
            HStack(spacing: AthlyTheme.Space.s3) {
                AthlyIconTile(systemImage: "crown.fill")

                VStack(alignment: .leading, spacing: 2) {
                    Text(subscriptionTitle)
                        .font(AthlyTheme.Typography.semibold(15))
                        .foregroundStyle(AthlyTheme.Color.text1)

                    HStack(spacing: 6) {
                        Circle()
                            .fill(subscriptionStatusColor)
                            .frame(width: 6, height: 6)
                            .accessibilityHidden(true)
                        Text(subscriptionStatus)
                            .font(AthlyTheme.Typography.semibold(13))
                            .foregroundStyle(subscriptionStatusColor)
                    }
                }

                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)

            Text(subscriptionDescription)
                .font(AthlyTheme.Typography.body(13))
                .foregroundStyle(AthlyTheme.Color.text2)
                .fixedSize(horizontal: false, vertical: true)

            if entitlementManager.paywallEnabled && !entitlementManager.isAdmin
                && (entitlementManager.trialDaysRemaining != nil || !entitlementManager.isEntitled) {
                Button("Ver planos") {
                    showPaywall = true
                }
                .buttonStyle(AthlySecondaryButtonStyle())
                .padding(.top, AthlyTheme.Space.s1)
                .accessibilityIdentifier("settings.subscribe")
            }

            Button("Gerenciar assinatura") {
                showCustomerCenter = true
            }
            .buttonStyle(AthlySecondaryButtonStyle())
            .padding(.top, AthlyTheme.Space.s1)
        }
        .padding(AthlyTheme.Space.s4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .athlySurface()
    }

    // MARK: - Integrações

    private var integrationsGroup: some View {
        AthlyListGroup {
            NavigationLink {
                HeartRateSettingsView()
            } label: {
                AthlyListRow(systemImage: "heart.text.clipboard",
                             title: Text("Frequência cardíaca"),
                             subtitle: Text("Dados, zonas e guia de esforço")) {
                    AthlyChevron()
                }
            }
            .buttonStyle(.plain)

            AthlyRowDivider()
            NavigationLink {
                HealthKitRunsView(showsPlanTab: false)
            } label: {
                AthlyListRow(
                    systemImage: "heart.fill",
                    title: Text("Apple Health"),
                    subtitle: Text("Importar corridas do Apple Health")
                ) {
                    AthlyChevron()
                }
            }
            .buttonStyle(.plain)

            if FeatureFlags.zeppSync {
                AthlyRowDivider()
                NavigationLink { ZeppConnectView() } label: {
                    AthlyListRow(systemImage: "stopwatch.fill",
                                 title: Text("Amazfit / Zepp"), subtitle: Text("Treinos e corridas")) { AthlyChevron() }
                }.buttonStyle(.plain)
            }

            if FeatureFlags.garminWatchSync {
                AthlyRowDivider()

                NavigationLink {
                    GarminConnectView()
                } label: {
                    AthlyListRow(
                        systemImage: "watch.analog",
                        title: Text("Relógio Garmin"),
                        subtitle: Text(garminSummary)
                    ) {
                        AthlyChevron()
                    }
                }
                .buttonStyle(.plain)
            }

            AthlyRowDivider()

            NavigationLink {
                ConnectedAccountsView(profile: profile) { updated in profile = updated }
            } label: {
                AthlyListRow(
                    systemImage: "link",
                    title: Text("Contas conectadas"),
                    subtitle: Text(connectedAccountsSummary)
                ) {
                    AthlyChevron()
                }
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Admin

    private var adminGroup: some View {
        AthlyListGroup {
            NavigationLink {
                AdminView()
            } label: {
                AthlyListRow(
                    systemImage: "wrench.and.screwdriver.fill",
                    tint: AthlyTheme.Color.violetText,
                    iconBackground: AthlyTheme.Color.violetSoft,
                    title: Text("Relatório de dados/IA"),
                    subtitle: Text("Visível apenas para administradores")
                ) {
                    AthlyChevron()
                }
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Sobre

    private var aboutGroup: some View {
        AthlyListGroup {
            AthlyListRow(title: Text("Versão")) {
                AthlyRowValue(text: Bundle.main.appVersionDisplay, color: AthlyTheme.Color.text3)
            }

            AthlyRowDivider()

            NavigationLink {
                PrivacyPolicyView()
            } label: {
                AthlyListRow(title: Text("Política de Privacidade")) { AthlyChevron() }
            }
            .buttonStyle(.plain)

            AthlyRowDivider()

            NavigationLink {
                SupportView()
            } label: {
                AthlyListRow(title: Text("Suporte")) { AthlyChevron() }
            }
            .buttonStyle(.plain)

            AthlyRowDivider()

            Link(destination: URL(string: "https://athlyproject.app/terms")!) {
                AthlyListRow(title: Text("Termos de Uso")) {
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(AthlyTheme.Color.text3)
                        .accessibilityHidden(true)
                }
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Conta

    private var accountGroup: some View {
        AthlyListGroup {
            if authViewModel.biometryKind != .none {
                biometricLoginRow
                AthlyRowDivider()
            }

            NavigationLink {
                AccountSettingsView()
            } label: {
                AthlyListRow(
                    systemImage: "person.crop.circle",
                    title: Text("Conta"),
                    subtitle: Text("Sessão e exclusão da conta")
                ) {
                    AthlyChevron()
                }
            }
            .buttonStyle(.plain)
        }
    }

    private var biometricLoginRow: some View {
        AthlyListRow(
            systemImage: authViewModel.biometryKind.systemImage,
            title: Text("Entrar com \(authViewModel.biometryKind.displayName)"),
            subtitle: Text("Volte à sua conta sem digitar a senha")
        ) {
            Toggle("Entrar com \(authViewModel.biometryKind.displayName)", isOn: Binding(
                get: { authViewModel.biometricLoginEnabled },
                set: { enabled in
                    guard !isUpdatingBiometricLogin else { return }
                    isUpdatingBiometricLogin = true
                    Task {
                        biometricLoginError = await authViewModel.setBiometricLogin(enabled)
                        isUpdatingBiometricLogin = false
                    }
                }
            ))
            .labelsHidden()
            .tint(AthlyTheme.Color.primary)
            .accessibilityIdentifier("settings.biometricLogin")
        }
    }

    private var logoutButton: some View {
        AthlyWideButton(background: AnyShapeStyle(Color.clear)) {
            showLogoutConfirmation = true
        } label: {
            Image(systemName: "rectangle.portrait.and.arrow.right")
                .font(.system(size: 15, weight: .semibold))
            Text("Sair da conta")
        }
    }

    // MARK: - Derivados

    private var subscriptionTitle: String {
        entitlementManager.isEntitled ? String(localized: "Athly Pro") : String(localized: "Plano gratuito")
    }

    private var subscriptionStatus: String {
        if let days = entitlementManager.trialDaysRemaining {
            return String(localized: "Teste · \(days) dias restantes")
        }
        return entitlementManager.isEntitled
            ? String(localized: "Assinatura ativa")
            : String(localized: "Sem assinatura ativa")
    }

    private var subscriptionStatusColor: Color {
        if entitlementManager.trialDaysRemaining != nil { return AthlyTheme.Color.warn }
        return entitlementManager.isEntitled ? AthlyTheme.Color.success : AthlyTheme.Color.text3
    }

    private var subscriptionDescription: String {
        if entitlementManager.trialDaysRemaining != nil {
            return String(localized: "Ao fim do teste, assine para continuar com todos os recursos.")
        }
        return entitlementManager.isEntitled
            ? String(localized: "Sua assinatura é cobrada e gerenciada pela App Store.")
            : String(localized: "Assine para desbloquear todos os recursos do Athly.")
    }

    private var garminSummary: String {
        guard let devices = garminDevices else {
            return String(localized: "Treinos da Athly no seu relógio")
        }
        if devices.isEmpty {
            return String(localized: "Não conectado")
        }
        return devices.contains(where: \.isActive)
            ? String(localized: "Conectado")
            : String(localized: "Aguardando o relógio…")
    }

    private var connectedAccountsSummary: String {
        var parts: [String] = []
        parts.append(
            profile?.appleLinked == true
                ? String(localized: "Apple vinculada")
                : String(localized: "Apple não vinculada")
        )
        parts.append(
            profile?.googleLinked == true
                ? String(localized: "Google vinculada")
                : String(localized: "Google não vinculada")
        )
        return parts.joined(separator: " · ")
    }

    private func loadProfileIfNeeded() async {
        guard profile == nil else { return }
        profile = try? await APIClient.shared.getUserProfile()
    }
}
