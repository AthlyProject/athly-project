import SwiftUI
import UIKit

struct MainTabView: View {
    @EnvironmentObject var planVM: TrainingPlanViewModel
    @EnvironmentObject var runStore: RunStore
    @EnvironmentObject var locationManager: LocationManager
    @State private var selectedTab: AppTab = .dashboard
    @State private var isRunInProgress = false
    @State private var pendingWorkout: WorkoutModel?

    /// Corrida ainda não reivindicada (Apple Health ou campo de dados do Garmin), detectada ao abrir o app.
    @State private var detectedRun: DetectedRunCandidate?
    @State private var isDetecting = false

    var body: some View {
        TabView(selection: $selectedTab) {
            DashboardView(selectedTab: $selectedTab, pendingWorkout: $pendingWorkout,
                          onOpenPlanCalendar: { selectedTab = .plan })
                .environment(\.isAppTabActive, selectedTab == .dashboard)
                .toolbar(.hidden, for: .tabBar)
                .tag(AppTab.dashboard)
            PlanView(onStartWorkout: { workout in
                pendingWorkout = workout
                selectedTab = .run
            })
                .environment(\.isAppTabActive, selectedTab == .plan)
                .toolbar(.hidden, for: .tabBar)
                .tag(AppTab.plan)
            RunStartView(locationManager: locationManager, isRunInProgress: $isRunInProgress, pendingWorkout: $pendingWorkout)
                .environment(\.isAppTabActive, selectedTab == .run)
                .toolbar(.hidden, for: .tabBar)
                .tag(AppTab.run)
            HistoryView()
                .environment(\.isAppTabActive, selectedTab == .history)
                .toolbar(.hidden, for: .tabBar)
                .tag(AppTab.history)
            ProfileView()
                .environment(\.isAppTabActive, selectedTab == .profile)
                .toolbar(.hidden, for: .tabBar)
                .tag(AppTab.profile)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !isRunInProgress {
                VStack(spacing: 0) {
                    Color.clear
                        .frame(height: AthlyTheme.Layout.floatingTabBarTopClearance)
                        .allowsHitTesting(false)

                    FloatingTabBar(selectedTab: $selectedTab)
                        .padding(.bottom, AthlyTheme.Layout.floatingTabBarBottomPadding)
                }
            }
        }
        .overlay(alignment: .top) {
            Group {
                if let error = planVM.generationErrorMessage {
                    generationNotice(isError: true, message: error)
                } else if planVM.showNextWeekNotice && !(selectedTab == .plan && planVM.isGeneratingInBackground) {
                    // On the Plan tab the screen already shows the generating state; skip the duplicate.
                    generationNotice(isError: false, message: String(localized: "Seus treinos estão sendo preparados. Avisaremos quando estiverem prontos."))
                }
            }
            .animation(AthlyTheme.Motion.easeOut(AthlyTheme.Motion.dMed), value: planVM.generationErrorMessage)
            .animation(AthlyTheme.Motion.easeOut(AthlyTheme.Motion.dMed), value: planVM.showNextWeekNotice)
        }
        .sheet(isPresented: $planVM.showWeekGenerationConfirmation) {
            weekGenerationSheet
        }
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { _ in
            guard planVM.pendingWeekGeneration != nil, !planVM.showWeekGenerationConfirmation,
                  UIApplication.shared.applicationState == .active,
                  !isRunInProgress, !isDetecting, detectedRun == nil else { return }
            // Child feedback/import sheets take priority; offer after they dismiss.
            let root = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
                .flatMap(\.windows).first(where: \.isKeyWindow)?.rootViewController
            guard root?.presentedViewController == nil else { return }
            planVM.offerWeekGeneration()
        }
        .ignoresSafeArea(.keyboard)
        .alert("Erro", isPresented: Binding(
            get: { planVM.errorMessage != nil },
            set: { if !$0 { planVM.errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) { planVM.errorMessage = nil }
        } message: {
            Text(planVM.errorMessage ?? "")
        }
        .fullScreenCover(item: $detectedRun) { candidate in
            DetectedRunView(
                candidate: candidate,
                onFinish: { detectedRun = nil },
                onOpenPlan: {
                    withAnimation(.easeInOut(duration: 0.2)) { selectedTab = .plan }
                }
            )
            .environmentObject(planVM)
            .environmentObject(runStore)
        }
        .onChange(of: planVM.confirmedWorkoutsRevision) { _ in
            runStore.reconcileConfirmedWorkouts(planVM.allWorkouts)
        }
        .task {
            await LocalStoresBootstrap.prepare()
            await runStore.loadIfNeeded()
            if planVM.confirmedWorkoutsRevision > 0 { runStore.reconcileConfirmedWorkouts(planVM.allWorkouts) }
            await detectUnclaimedRun()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            planVM.refreshCalendar()
            Task { await planVM.refreshAutomaticGeneration() }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name.NSSystemTimeZoneDidChange)) { _ in
            planVM.refreshCalendar()
            Task { await planVM.refreshAutomaticGeneration() }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            planVM.refreshCalendar()
            Task { await planVM.loadIfNeeded(); await detectUnclaimedRun() }
        }
    }

    // MARK: - Week generation notice

    private func generationNotice(isError: Bool, message: String) -> some View {
        PlanGenerationNotice(
            isError: isError,
            message: message,
            canRetry: isError && planVM.canRetryGeneration,
            retryDisabled: planVM.isResumingPlan || planVM.isConfirmingWeek,
            onRetry: { planVM.presentWeekGenerationConfirmation() },
            onClose: {
                planVM.showNextWeekNotice = false
                planVM.generationErrorMessage = nil
            }
        )
        .padding(.horizontal, AthlyTheme.Space.s4)
        .padding(.top, AthlyTheme.Space.s2)
        .transition(.move(edge: .top).combined(with: .opacity))
    }

    // MARK: - Week generation confirmation

    private var weekGenerationSheet: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 0) {
                PlanGeneratingMark(size: 48)
                    .padding(.bottom, AthlyTheme.Space.s5)

                Text(planVM.pendingWeekGeneration?.buttonTitle ?? String(localized: "Gerar treinos"))
                    .font(AthlyTheme.Typography.heading(24))
                    .foregroundStyle(AthlyTheme.Color.text1)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.bottom, AthlyTheme.Space.s2)

                if let pending = planVM.pendingWeekGeneration {
                    HStack(spacing: AthlyTheme.Space.s2) {
                        Image(systemName: "calendar")
                            .font(.system(size: 13, weight: .semibold))
                            .accessibilityHidden(true)
                        Text(pending.periodLabel)
                            .font(AthlyTheme.Typography.mono(14))
                    }
                    .foregroundStyle(AthlyTheme.Color.text2)
                    .padding(.bottom, AthlyTheme.Space.s5)
                }

                Text("Antes de gerar, confira se você já importou suas corridas e ajustou os treinos realizados. Os treinos ainda pendentes da semana encerrada serão marcados como pulados.")
                    .font(AthlyTheme.Typography.body(15))
                    .foregroundStyle(AthlyTheme.Color.text2)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: AthlyTheme.Space.s6)

                VStack(spacing: AthlyTheme.Space.s3) {
                    Button("Gerar agora") { Task { await planVM.confirmWeekGeneration() } }
                        .buttonStyle(AthlyPrimaryButtonStyle())
                        .disabled(planVM.isConfirmingWeek)
                    Button("Agora não") { planVM.showWeekGenerationConfirmation = false }
                        .buttonStyle(AthlyGhostButtonStyle())
                }
            }
            .padding(.horizontal, AthlyTheme.Space.s5)
            .padding(.top, AthlyTheme.Space.s2)
            .padding(.bottom, AthlyTheme.Space.s4)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(AthlyTheme.Color.bgAlt.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fechar") { planVM.showWeekGenerationConfirmation = false }
                        .foregroundStyle(AthlyTheme.Color.text2)
                }
            }
            .toolbarBackground(AthlyTheme.Color.bgAlt, for: .navigationBar)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private var hasPresentedModal: Bool {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows).first(where: \.isKeyWindow)?.rootViewController?.presentedViewController != nil
    }

    /// Procura uma corrida (do Garmin ou do Apple Health) que o Athly não iniciou nem vinculou.
    /// Oportunista: nunca bloqueia a abertura do app e nunca mostra erro.
    private func detectUnclaimedRun() async {
        // Não interromper uma corrida em andamento, nem empilhar detecções/telas.
        guard !isRunInProgress, !isDetecting, detectedRun == nil, !hasPresentedModal else { return }
        isDetecting = true
        let session = await APIClient.shared.heartRateSessionIdentifier
        defer { isDetecting = false }

        // O caminho "vincular a um treino" precisa do plano carregado para ter candidatos.
        if planVM.allWorkouts.isEmpty {
            await planVM.loadData(reportErrors: false, force: false)
        }

        guard let run = await DetectedRunService.detect(localSessions: runStore.sessions) else { return }
        guard !isRunInProgress, detectedRun == nil, !hasPresentedModal,
              session == (await APIClient.shared.heartRateSessionIdentifier) else { return }
        detectedRun = run
    }
}

private struct AppTabActiveKey: EnvironmentKey {
    static let defaultValue = true
}

extension EnvironmentValues {
    var isAppTabActive: Bool {
        get { self[AppTabActiveKey.self] }
        set { self[AppTabActiveKey.self] = newValue }
    }
}
