import SwiftUI

/// Conta (design v2): sessão e zona de risco, com o alerta destrutivo de exclusão.
struct AccountSettingsView: View {
    @EnvironmentObject var authViewModel: AuthViewModel

    @State private var showDeleteConfirmation = false
    @State private var showLogoutConfirmation = false
    @State private var isDeletingAccount = false
    @State private var deleteError: String?

    var body: some View {
        ZStack {
            AthlyTheme.Color.bg
                .ignoresSafeArea()

            RadialGradient(
                colors: [AthlyTheme.Color.danger.opacity(0.10), .clear],
                center: .init(x: 1.0, y: 0.85),
                startRadius: 0, endRadius: 220
            )
            .ignoresSafeArea()

            ScrollView {
                VStack(spacing: AthlyTheme.Space.s2) {
                    AthlySectionLabel("Sessão")
                    AthlyListGroup {
                        Button {
                            showLogoutConfirmation = true
                        } label: {
                            AthlyListRow(
                                systemImage: "rectangle.portrait.and.arrow.right",
                                title: Text("Sair da conta"),
                                subtitle: Text("Encerra a sessão neste dispositivo")
                            )
                        }
                        .buttonStyle(.plain)
                    }

                    AthlySectionLabel("Zona de risco", color: AthlyTheme.Color.dangerInk)
                    AthlyListGroup(border: AthlyTheme.Color.dangerB) {
                        Button {
                            showDeleteConfirmation = true
                        } label: {
                            AthlyListRow(
                                systemImage: "trash",
                                tint: AthlyTheme.Color.dangerInk,
                                iconBackground: AthlyTheme.Color.dangerSoft,
                                title: Text("Excluir conta"),
                                titleColor: AthlyTheme.Color.dangerInk,
                                subtitle: Text("Apaga plano, treinos e histórico")
                            ) {
                                if isDeletingAccount {
                                    ProgressView()
                                        .tint(AthlyTheme.Color.danger)
                                        .scaleEffect(0.8)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                        .disabled(isDeletingAccount)
                    }

                    Text("A exclusão é permanente e não pode ser desfeita. Todos os seus dados são removidos dos nossos servidores.")
                        .font(AthlyTheme.Typography.body(13))
                        .foregroundStyle(AthlyTheme.Color.text3)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, AthlyTheme.Space.s1)
                        .padding(.top, AthlyTheme.Space.s1)

                    if let deleteError {
                        Text(deleteError)
                            .font(AthlyTheme.Typography.body(13))
                            .foregroundStyle(AthlyTheme.Color.dangerInk)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 4)
                    }
                }
                .padding(.horizontal, AthlyTheme.Space.s4)
                .padding(.bottom, AthlyTheme.Space.s4)
            }
            .scrollContentBackground(.hidden)
            .athlyTabBarContentClearance()
        }
        .navigationTitle("Conta")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Sair da conta", isPresented: $showLogoutConfirmation, titleVisibility: .hidden) {
            Button("Sair da conta", role: .destructive) {
                Task { await authViewModel.logout() }
            }
            Button("Cancelar", role: .cancel) {}
        }
        .alert("Excluir conta", isPresented: $showDeleteConfirmation) {
            Button("Cancelar", role: .cancel) {}
            Button("Excluir", role: .destructive) {
                Task { await deleteAccount() }
            }
        } message: {
            Text("Isso apaga permanentemente sua conta e todos os seus dados (plano, treinos e histórico). Esta ação não pode ser desfeita.")
        }
    }

    private func deleteAccount() async {
        isDeletingAccount = true
        deleteError = nil
        let ok = await authViewModel.deleteAccount()
        isDeletingAccount = false
        if !ok {
            deleteError = authViewModel.errorMessage ?? String(localized: "Não foi possível excluir a conta. Tente novamente.")
        }
        // Em caso de sucesso, authViewModel.isAuthenticated vira false e a RootView volta ao login.
    }
}
